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
    transfer.AddHeader("Accept", "application/json")
    if args.headers <> invalid then transfer.SetHeaders(args.headers)
    if args.operation = "podcast" then transfer.AddHeader("Accept", "application/rss+xml,application/xml,text/xml")
    if args.body <> invalid
        transfer.AddHeader("Content-Type", "application/json")
        started = transfer.AsyncPostFromString(FormatJson(args.body))
    else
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
    if response.status = 200 and Len(event.GetString()) <= 2097152
        if args.operation = "podcast"
            response.data = PodcastEpisodes(event.GetString())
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
    if LCase(feed.GetName()) <> "rss" then return invalid
    channel = feed.GetNamedElements("channel")
    if channel.Count() <> 1 then return invalid
    episodes = []
    safeUrl = CreateObject("roRegex", "^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/[^[:space:]#]+$", "i")
    for each item in channel[0].GetNamedElements("item")
        title = item.GetNamedElements("title")
        if title.Count() = 1
            for each enclosure in item.GetNamedElements("enclosure")
                attributes = enclosure.GetAttributes()
                url = invalid
                mime = invalid
                if attributes <> invalid
                    url = attributes.Lookup("url")
                    mime = attributes.Lookup("type")
                end if
                if url <> invalid and mime <> invalid
                    if Len(url) <= 1800 and safeUrl.IsMatch(url) and LCase(mime) = "audio/mpeg"
                        label = Left(title[0].GetText().Trim(), 180)
                        if label = "" then label = "Podcast episode"
                        episodes.Push({title:label, action:"audioEpisode", url:url, format:"mp3"})
                        exit for
                    end if
                end if
            end for
        end if
        if episodes.Count() >= 100 then exit for
    end for
    return episodes
end function
