sub Init()
    m.top.functionName = "RunRequest"
end sub

sub RunRequest()
    args = m.top.request
    m.top.request = {}
    transfer = CreateObject("roUrlTransfer")
    port = CreateObject("roMessagePort")
    transfer.SetMessagePort(port)
    certificates = "common:/certs/ca-bundle.crt"
    if args.certificatePath <> invalid and args.certificatePath <> "" then certificates = args.certificatePath
    transfer.SetCertificatesFile(certificates)
    transfer.EnablePeerVerification(true)
    transfer.EnableHostVerification(true)
    transfer.SetUrl(args.url)
    if args.operation="textBook"
        transfer.AddHeader("Accept","text/plain")
        transfer.AddHeader("Accept-Encoding","identity")
        path="tmp:/pleazyng-text.txt"
        fs=CreateObject("roFileSystem")
        if fs.Exists(path) then fs.Delete(path)
        result=FetchText(transfer,port,fs,path)
        if fs.Exists(path) then fs.Delete(path)
        status=0
        if result<>invalid then status=200
        m.top.result={operation:args.operation,status:status,data:result}
        return
    end if
    if args.operation <> "playlist" and args.operation <> "podcast" then transfer.AddHeader("Accept", "application/json")
    if args.headers <> invalid then transfer.SetHeaders(args.headers)
    if args.operation = "podcast" then transfer.AddHeader("Accept", "application/rss+xml,application/atom+xml,application/xml,text/xml")
    if args.operation = "playlist" then transfer.AddHeader("Accept", "audio/x-mpegurl,application/vnd.apple.mpegurl,text/plain")
    if args.rawBody <> invalid
        if GetInterface(args.rawBody, "ifString") = invalid or Len(args.rawBody) = 0 or Len(args.rawBody) > 8192
            m.top.result = { operation: args.operation, status: 0 }
            return
        end if
        transfer.AddHeader("Content-Type", "application/x-www-form-urlencoded")
        started = transfer.AsyncPostFromString(args.rawBody)
    else if args.body <> invalid
        transfer.AddHeader("Content-Type", "application/json")
        started = transfer.AsyncPostFromString(FormatJson(args.body))
    else
        if args.operation = "dvrCancel" or (args.operation = "videoReport" and args.remove = true) then transfer.SetRequest("DELETE")
        started = transfer.AsyncGetToString()
    end if
    if not started
        m.top.result = { operation: args.operation, status: 0 }
        return
    end if
    event = Wait(15000, port)
    if Type(event) <> "roUrlEvent"
        transfer.AsyncCancel()
        m.top.result = { operation: args.operation, status: 0 }
        return
    end if
    response = { operation: args.operation, status: event.GetResponseCode() }
    if response.status = 200 and Len(event.GetString()) > 0 and Len(event.GetString()) <= 2097152
        if args.operation = "podcast"
            response.data = PodcastEpisodes(event.GetString())
        else if args.operation = "playlist"
            response.data = MediaPlaylist(event.GetString())
        else
            response.data = ParseJson(event.GetString())
        end if
    end if
    m.top.result = response
end sub

function PodcastEpisodes(body as string) as dynamic
    if CreateObject("roRegex", "<![[:space:]]*(DOCTYPE|ENTITY)", "i").IsMatch(body) then return invalid
    feed = CreateObject("roXMLElement")
    if not feed.Parse(body) then return invalid
    atom = LCase(feed.GetName()) = "feed"
    tag = "enclosure"
    if atom
        items = feed.GetNamedElements("entry")
        tag = "link"
    else
        if LCase(feed.GetName()) <> "rss" then return invalid
        channel = feed.GetNamedElements("channel")
        if channel.Count() <> 1 then return invalid
        items = channel[0].GetNamedElements("item")
    end if
    episodes = []
    safeUrl = CreateObject("roRegex", "^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/[^[:space:]#]+$", "i")
    for each item in items
        title = item.GetNamedElements("title")
        if title.Count() = 1
            for each enclosure in item.GetNamedElements(tag)
                episode = PodcastLink(enclosure.GetAttributes(), atom, safeUrl)
                if episode <> invalid
                    label = Left(title[0].GetText().Trim(), 180)
                    if label = "" then label = "Podcast episode"
                    episode.title = label
                    episodes.Push(episode)
                    exit for
                end if
            end for
        end if
        if episodes.Count() >= 100 then exit for
    end for
    return episodes
end function

function PodcastLink(attributes as dynamic, atom as boolean, safeUrl as object) as dynamic
    if attributes = invalid then return invalid
    if atom
        if attributes.Lookup("rel") <> "enclosure" then return invalid
        url = attributes.Lookup("href")
    else
        url = attributes.Lookup("url")
    end if
    mime = attributes.Lookup("type")
    if url = invalid or mime = invalid then return invalid
    if Len(url) > 1800 or not safeUrl.IsMatch(url) then return invalid
    format = ""
    if LCase(mime) = "audio/mpeg" then format = "mp3"
    if LCase(mime) = "audio/mp4" or LCase(mime) = "audio/x-m4a" then format = "mp4"
    if format = "" then return invalid
    return {action:"audioEpisode", url:url, format:format}
end function

function MediaPlaylist(body as string) as object
    rows = []
    if Len(body) > 2097152 or Instr(1, body, "#EXT-X-") > 0 then return rows
    safe = CreateObject("roRegex", "^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/[^\s#?]*[.](mp4|m3u8|mp3|m4a|m4b)([?][^\s#]*)?$", "i")
    title = ""
    seen = {}
    seen.SetModeCaseSensitive()
    for each raw in body.Split(Chr(10))
        line = raw.Trim()
        if Left(line, 8) = "#EXTINF:"
            comma = Instr(1, line, ",")
            title = ""
            if comma > 0 then title = Left(Mid(line, comma + 1).Trim(), 120)
            if Instr(1, title, "://") > 0 then title = ""
        else if line <> "" and Left(line, 1) <> "#"
            if Len(line) <= 1800 and safe.IsMatch(line) and not seen.DoesExist(line)
                seen[line] = true
                path = LCase(line.Split("?")[0])
                ext = Right(path, 4)
                if title = "" then title = "Track " + (rows.Count() + 1).ToStr()
                action = "channelVideo"
                format = "mp4"
                if Right(path, 5) = ".m3u8" then format = "hls"
                if ext = ".mp3" or ext = ".m4a" or ext = ".m4b" then action = "audioEpisode"
                if ext = ".mp3" then format = "mp3"
                rows.Push({title:title, url:line, action:action, format:format})
                if rows.Count() >= 200 then exit for
            end if
            title = ""
        end if
    end for
    return rows
end function

' Stream to temporary storage. Enforce the limit while receiving and
' before reading any file into memory. Never write the address to registry.
function FetchText(transfer as object, port as object, fs as object, path as string) as dynamic
    timeout=CreateObject("roTimespan")
    timeout.Mark()
    if not transfer.AsyncGetToFile(path) then return invalid
    while timeout.TotalMilliseconds()<20000
        event=Wait(50,port)
        size=0
        if fs.Exists(path)
            info=fs.Stat(path)
            if Type(info)<>"roAssociativeArray" then exit while
            size=info.size
            if size>2097152 then exit while
        end if
        if Type(event)="roUrlEvent"
            if event.GetResponseCode()<>200 or size<1 then return invalid
            headers=event.GetResponseHeaders()
            mime=headers["content-type"]
            if GetInterface(mime,"ifString")=invalid then return invalid
            if LCase(mime.Split(";")[0].Trim())<>"text/plain" then return invalid
            bytes=CreateObject("roByteArray")
            if not bytes.ReadFile(path) then return invalid
            digest=CreateObject("roEVPDigest")
            if digest.Setup("sha256")<>0 then return invalid
            hash=RokuSha256Hex(digest.Process(bytes))
            if hash="" then return invalid
            return {pages:BookPages(bytes.ToAsciiString()),id:hash}
        end if
    end while
    transfer.AsyncCancel()
    return invalid
end function
