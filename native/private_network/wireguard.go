package main

import (
	"context"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"strconv"
	"strings"
	"time"

	"golang.zx2c4.com/wireguard/conn"
	"golang.zx2c4.com/wireguard/device"
	"golang.zx2c4.com/wireguard/tun/netstack"
)

type config struct {
	addresses, dns []netip.Addr
	mtu            int
	ipc            strings.Builder
	routes         []netip.Prefix
}

func parse(raw string) (*config, error) {
	bad := errors.New("Check your WireGuard file, keys, peer and network addresses.")
	if len(raw) > 65536 {
		return nil, bad
	}
	c := &config{mtu: 1420}
	var sections []map[string]string
	for _, line := range strings.Split(raw, "\n") {
		line = strings.TrimSpace(strings.SplitN(line, "#", 2)[0])
		if line == "" {
			continue
		}
		if (line == "[Interface]" && len(sections) == 0) || (line == "[Peer]" && len(sections) > 0) {
			sections = append(sections, map[string]string{})
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		k = strings.TrimSpace(k)
		v = strings.TrimSpace(v)
		if !ok || len(sections) == 0 || v == "" || strings.ContainsAny(v, "\r\x00") {
			return nil, bad
		}
		m := sections[len(sections)-1]
		if m[k] != "" {
			if k != "Address" && k != "AllowedIPs" && k != "DNS" {
				return nil, bad
			}
			v = m[k] + "," + v
		}
		m[k] = v
	}
	if len(sections) < 2 {
		return nil, bad
	}
	for i, m := range sections {
		key, field := "PrivateKey", "private_key"
		if i > 0 {
			key, field = "PublicKey", "public_key"
		}
		for _, p := range [][2]string{{key, field}, {"PresharedKey", "preshared_key"}} {
			if p[0] == "PresharedKey" && (i == 0 || m[p[0]] == "") {
				continue
			}
			b, err := base64.StdEncoding.DecodeString(m[p[0]])
			if err != nil || len(b) != 32 || string(b) == string(make([]byte, 32)) {
				return nil, bad
			}
			fmt.Fprintf(&c.ipc, "%s=%s\n", p[1], hex.EncodeToString(b))
			delete(m, p[0])
		}
		if i > 0 && (m["Endpoint"] == "" || m["AllowedIPs"] == "") {
			return nil, bad
		}
		for k, v := range m {
			switch {
			case i == 0 && k == "Address", i > 0 && k == "AllowedIPs":
				for _, s := range strings.Split(v, ",") {
					s = strings.TrimSpace(s)
					p, err := netip.ParsePrefix(s)
					if err != nil && i == 0 {
						if a, e := netip.ParseAddr(s); e == nil {
							p = netip.PrefixFrom(a, a.BitLen())
							err = nil
						}
					}
					if err != nil {
						return nil, bad
					}
					if i == 0 {
						c.addresses = append(c.addresses, p.Addr())
					} else {
						c.routes = append(c.routes, p)
						fmt.Fprintf(&c.ipc, "allowed_ip=%s\n", p.Masked())
					}
				}
			case i == 0 && k == "DNS":
				for _, s := range strings.Split(v, ",") {
					a, e := netip.ParseAddr(strings.TrimSpace(s))
					if e != nil {
						return nil, bad
					}
					c.dns = append(c.dns, a)
				}
			case i > 0 && k == "Endpoint":
				host, port, e := net.SplitHostPort(v)
				n, err := strconv.ParseUint(port, 10, 16)
				if host == "" || e != nil || err != nil || n == 0 {
					return nil, bad
				}
				fmt.Fprintf(&c.ipc, "endpoint=%s\n", v)
			case i == 0 && k == "MTU", i == 0 && k == "ListenPort", i > 0 && k == "PersistentKeepalive":
				n, e := strconv.ParseUint(v, 10, 16)
				if e != nil {
					return nil, bad
				}
				switch k {
				case "MTU":
					if n < 576 || n > 9000 {
						return nil, bad
					}
					c.mtu = int(n)
				case "ListenPort":
					fmt.Fprintf(&c.ipc, "listen_port=%d\n", n)
				default:
					fmt.Fprintf(&c.ipc, "persistent_keepalive_interval=%d\n", n)
				}
			default:
				return nil, errors.New("Unsupported option. Use a plain WireGuard configuration without scripts or system routes.")
			}
		}
	}
	if len(c.addresses) == 0 {
		return nil, bad
	}
	return c, nil
}

func (s *session) wire(raw string) error {
	c, e := parse(raw)
	if e != nil {
		return e
	}
	if a, e := netip.ParseAddr(s.host); e == nil {
		ok := false
		for _, p := range c.routes {
			ok = ok || p.Contains(a)
		}
		if !ok {
			return errors.New("This server is outside the networks allowed by your file.")
		}
	} else if len(c.dns) == 0 {
		return errors.New("Use the server IP address or include a private DNS server.")
	}
	tun, stack, e := netstack.CreateNetTUN(c.addresses, c.dns, c.mtu)
	if e != nil {
		return errors.New("Could not create the private network.")
	}
	d := device.NewDevice(tun, conn.NewDefaultBind(), device.NewLogger(device.LogLevelSilent, ""))
	s.stop = d.Close
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	lines := strings.Split(c.ipc.String(), "\n")
	for i, l := range lines {
		if addr, ok := strings.CutPrefix(l, "endpoint="); ok {
			h, p, _ := net.SplitHostPort(addr)
			ips, e := net.DefaultResolver.LookupNetIP(ctx, "ip", h)
			if e != nil || len(ips) == 0 {
				return errors.New("Could not find the WireGuard endpoint.")
			}
			lines[i] = "endpoint=" + net.JoinHostPort(ips[0].Unmap().String(), p)
		}
	}
	if d.IpcSet(strings.Join(lines, "\n")) != nil || d.Up() != nil {
		return errors.New("Could not start WireGuard. Check your keys and listen port.")
	}
	s.dial = stack.DialContext
	return nil
}
