package main

import (
	"bytes"
	"encoding/xml"
	"errors"
	"io"
	"net"
	"net/url"
	"regexp"
	"strings"
)

const maxGatewayManifestBytes = 4 << 20

type gatewayProxyContextKey struct{}

type gatewayProxyContext struct {
	publicScheme string
	publicHost   string
	pathToken    string
}

var gatewayURIAttribute = regexp.MustCompile(`URI="([^"]+)"`)

func isGatewayManifest(path, contentType string) bool {
	path = strings.ToLower(path)
	contentType = strings.ToLower(contentType)
	return strings.HasSuffix(path, ".m3u8") || strings.HasSuffix(path, ".mpd") ||
		strings.Contains(contentType, "mpegurl") || strings.Contains(contentType, "dash+xml")
}

// gatewayManifestContentType prevents an upstream media server from labelling
// rewritten HLS or DASH data as active HTML or script content.
func gatewayManifestContentType(path, contentType string) string {
	path = strings.ToLower(path)
	contentType = strings.ToLower(contentType)
	if strings.HasSuffix(path, ".mpd") || strings.Contains(contentType, "dash+xml") {
		return "application/dash+xml"
	}
	return "application/vnd.apple.mpegurl"
}

func rewriteGatewayManifest(body []byte, source *url.URL, contentType string, gateway gatewayProxyContext) ([]byte, error) {
	if source == nil || gateway.pathToken == "" || gateway.publicHost == "" || gateway.publicScheme != "https" {
		return nil, errors.New("invalid private gateway context")
	}
	if strings.HasSuffix(strings.ToLower(source.Path), ".mpd") || strings.Contains(strings.ToLower(contentType), "dash+xml") {
		return rewriteGatewayDASH(body, source, gateway)
	}
	if strings.HasSuffix(strings.ToLower(source.Path), ".m3u8") || strings.Contains(strings.ToLower(contentType), "mpegurl") {
		return rewriteGatewayHLS(body, source, gateway)
	}
	return nil, errors.New("unknown private manifest type")
}

func rewriteGatewayURI(raw string, base *url.URL, gateway gatewayProxyContext) (string, error) {
	value, _, err := rewriteGatewayReference(raw, base, gateway)
	return value, err
}

func rewriteGatewayReference(raw string, base *url.URL, gateway gatewayProxyContext) (string, *url.URL, error) {
	ref, err := url.Parse(strings.TrimSpace(raw))
	if err != nil || ref.User != nil || ref.Fragment != "" {
		return "", nil, errors.New("invalid manifest URI")
	}
	target := base.ResolveReference(ref)
	if target.User != nil || !sameGatewayOrigin(target, base) {
		return "", nil, errors.New("manifest URI left the configured server origin")
	}
	path := target.EscapedPath()
	if path == "" {
		path = "/"
	} else if !strings.HasPrefix(path, "/") {
		path = "/" + path
	}
	result := gateway.publicScheme + "://" + gateway.publicHost + "/" + gateway.pathToken + path
	if target.RawQuery != "" {
		result += "?" + target.RawQuery
	}
	return result, target, nil
}

func sameGatewayOrigin(a, b *url.URL) bool {
	if a == nil || b == nil || !strings.EqualFold(a.Scheme, b.Scheme) {
		return false
	}
	return strings.EqualFold(gatewayHostPort(a), gatewayHostPort(b))
}

func gatewayHostPort(u *url.URL) string {
	if u.Port() != "" {
		return net.JoinHostPort(strings.ToLower(u.Hostname()), u.Port())
	}
	port := ""
	switch strings.ToLower(u.Scheme) {
	case "http":
		port = "80"
	case "https":
		port = "443"
	}
	if port == "" {
		return strings.ToLower(u.Hostname())
	}
	return net.JoinHostPort(strings.ToLower(u.Hostname()), port)
}

func rewriteGatewayHLS(body []byte, source *url.URL, gateway gatewayProxyContext) ([]byte, error) {
	if len(body) > maxGatewayManifestBytes {
		return nil, errors.New("manifest is too large")
	}
	if !bytes.HasPrefix(body, []byte("#EXTM3U\n")) && !bytes.HasPrefix(body, []byte("#EXTM3U\r\n")) {
		return nil, errors.New("invalid HLS manifest header")
	}
	text := string(body)
	lines := strings.Split(text, "\n")
	for i, line := range lines {
		cr := ""
		content := line
		if strings.HasSuffix(content, "\r") {
			content = strings.TrimSuffix(content, "\r")
			cr = "\r"
		}
		if content == "" {
			continue
		}
		if strings.HasPrefix(content, "#") {
			var rewriteErr error
			lines[i] = gatewayURIAttribute.ReplaceAllStringFunc(content, func(attribute string) string {
				if rewriteErr != nil {
					return attribute
				}
				match := gatewayURIAttribute.FindStringSubmatch(attribute)
				if len(match) != 2 {
					return attribute
				}
				value, err := rewriteGatewayURI(match[1], source, gateway)
				if err != nil {
					rewriteErr = err
					return attribute
				}
				return `URI="` + value + `"`
			}) + cr
			if rewriteErr != nil {
				return nil, rewriteErr
			}
			continue
		}
		value, err := rewriteGatewayURI(strings.TrimSpace(content), source, gateway)
		if err != nil {
			return nil, err
		}
		lines[i] = value + cr
	}
	return []byte(strings.Join(lines, "\n")), nil
}

func rewriteGatewayDASH(body []byte, source *url.URL, gateway gatewayProxyContext) ([]byte, error) {
	if len(body) > maxGatewayManifestBytes {
		return nil, errors.New("manifest is too large")
	}
	decoder := xml.NewDecoder(bytes.NewReader(body))
	var output bytes.Buffer
	encoder := xml.NewEncoder(&output)
	stack := make([]string, 0, 16)
	bases := []*url.URL{source}
	rootSeen := false
	for {
		token, err := decoder.Token()
		if err == io.EOF {
			break
		}
		if err != nil {
			return nil, err
		}
		switch value := token.(type) {
		case xml.StartElement:
			if !rootSeen {
				rootSeen = true
				if !strings.EqualFold(value.Name.Local, "MPD") {
					return nil, errors.New("invalid DASH manifest root")
				}
			}
			stack = append(stack, value.Name.Local)
			base := source
			if len(bases) > 0 {
				base = bases[len(bases)-1]
			}
			bases = append(bases, base)
			for index := range value.Attr {
				if !gatewayDASHURIAttribute(value.Attr[index].Name.Local) || value.Attr[index].Value == "" {
					continue
				}
				rewritten, err := rewriteGatewayURI(value.Attr[index].Value, base, gateway)
				if err != nil {
					return nil, err
				}
				value.Attr[index].Value = rewritten
			}
			token = value
		case xml.EndElement:
			if len(stack) > 0 {
				stack = stack[:len(stack)-1]
			}
			if len(bases) > 1 {
				bases = bases[:len(bases)-1]
			}
		case xml.CharData:
			if len(stack) > 0 && (strings.EqualFold(stack[len(stack)-1], "BaseURL") || strings.EqualFold(stack[len(stack)-1], "Location")) {
				text := string(value)
				trimmed := strings.TrimSpace(text)
				if trimmed != "" {
					base := source
					if len(bases) > 1 {
						base = bases[len(bases)-2]
					}
					rewritten, target, err := rewriteGatewayReference(trimmed, base, gateway)
					if err != nil {
						return nil, err
					}
					if strings.EqualFold(stack[len(stack)-1], "BaseURL") && len(bases) > 1 {
						bases[len(bases)-2] = target
					}
					value = xml.CharData([]byte(strings.Replace(text, trimmed, rewritten, 1)))
					token = value
				}
			}
		}
		if err := encoder.EncodeToken(token); err != nil {
			return nil, err
		}
	}
	if err := encoder.Flush(); err != nil {
		return nil, err
	}
	if !rootSeen {
		return nil, errors.New("empty DASH manifest")
	}
	return output.Bytes(), nil
}

func gatewayDASHURIAttribute(name string) bool {
	switch strings.ToLower(name) {
	case "media", "initialization", "sourceurl", "index":
		return true
	default:
		return false
	}
}
