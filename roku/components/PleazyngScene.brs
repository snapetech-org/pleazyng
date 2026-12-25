sub Init()
    m.menu = m.top.FindNode("menu")
    m.heading = m.top.FindNode("heading")
    m.status = m.top.FindNode("status")
    m.player = m.top.FindNode("player")
    m.highBitrate = false
    m.steamFrame = m.top.FindNode("steamFrame")
    m.steamFrame.ObserveField("loadStatus", "OnSteamPictureLoaded")
    m.steamGame = invalid
    m.audio = m.top.FindNode("audio")
    m.audio.ObserveField("state", "OnAudioState")
    m.audioCurrent = invalid
    m.audioPositions = {}
    m.episodes = []
    m.store = m.top.FindNode("store")
    m.spotlight = m.top.FindNode("spotlight")
    m.selection = m.top.FindNode("selection")
    m.position = m.top.FindNode("position")
    m.privatePairOverlay = m.top.FindNode("privatePair")
    m.privatePairCodeNode = m.top.FindNode("privatePairCode")
    m.privatePairHeading = m.top.FindNode("privatePairHeading")
    m.privatePairInstructions = m.top.FindNode("privatePairInstructions")
    m.privatePairStatus = m.top.FindNode("privatePairStatus")
    m.privatePairTask = m.top.FindNode("privatePairTask")
    m.privatePairTask.ObserveField("pairCode", "OnPrivatePairCode")
    m.privatePairTask.ObserveField("status", "OnPrivatePairStatus")
    m.privatePairTask.ObserveField("result", "OnPrivatePairResult")
    m.privateProfile = RokuPrivateLoadProfile()
    m.menu.ObserveField("itemFocused", "OnMenuFocus")
    m.menu.ObserveField("itemSelected", "OnMenuSelection")
    m.player.ObserveField("state", "OnPlayerState")
    m.store.ObserveField("requestStatus", "OnRokuPay")
    m.store.ObserveField("purchases", "OnRokuHistory")
    m.registry = invalid
    m.token = ""
    m.mediaToken = ""
    m.giftEnabled = false
    m.accountAvailable = false
    m.storeBusy = false
    m.mediaPage = 0
    m.mediaRows = []
    m.request = invalid
    ShowHome("Connect a media server or sign in to Pleazyng lifetime access.")
    AccountRequest("capabilities", invalid)
end sub

sub ShowMenu(heading as string, message as string, entries as object, screen as string)
    m.screen = screen
    m.entries = entries
    m.heading.text = heading
    m.status.text = message
    content = CreateObject("roSGNode", "ContentNode")
    for each entry in entries
        row = content.CreateChild("ContentNode")
        row.title = entry.title
    end for
    m.menu.content = content
    m.menu.jumpToItem = 0
    UpdateSpotlight(0)
    m.menu.SetFocus(true)
end sub

sub OnMenuFocus(event as object)
    UpdateSpotlight(event.GetData())
end sub

sub UpdateSpotlight(index as integer)
    if index < 0 or index >= m.entries.Count()
        m.position.text = ""
        m.selection.text = ""
        return
    end if
    m.position.text = (index + 1).ToStr() + " / " + m.entries.Count().ToStr()
    m.selection.text = m.entries[index].title
end sub

sub ShowHome(message as string)
    entries = [{title:"Connect to Jellyfin", action:"jellyfin"}, {title:"Connect to Emby", action:"emby"}, {title:"Connect a Plex server", action:"plex"}, {title:"Play an HTTPS MP4 or HLS stream", action:"stream"}]
    entries.Push({title:"Browse an RSS podcast feed", action:"podcast"})
    entries.Push({title:"Listen to an HTTPS audio file", action:"audio"})
    entries.Push({title:"Play Steam Remote Play", action:"steam"})
    entries.Push({title:"Play Moonlight", action:"moonlight"})
    if m.privateProfile = invalid
        entries.Push({title:"Pair a private connection from your phone", action:"privatePair"})
    else if m.privateProfile.locked = true
        entries.Push({title:"Repair saved private connection", action:"privatePair"})
        entries.Push({title:"Forget saved private connection", action:"forgetPrivate"})
    else
        entries.Push({title:"Connect to saved Jellyfin over private connection", action:"privateJellyfin"})
        entries.Push({title:"Connect to saved Emby over private connection", action:"privateEmby"})
        entries.Push({title:"Connect to saved Plex over private connection", action:"privatePlex"})
        entries.Push({title:"Pair another private connection", action:"privatePair"})
        entries.Push({title:"Forget saved private connection", action:"forgetPrivate"})
    end if
    if m.episodes.Count() > 0 then entries.Push({title:"Return to podcast episodes", action:"episodes"})
    if m.mediaToken <> ""
        entries.Push({title:"Browse connected library", action:"library"})
        if m.mediaSource <> "plex"
            quality = "8 Mbps"
            if m.highBitrate then quality = "24 Mbps"
            entries.Push({title:"Video bitrate limit: " + quality, action:"quality"})
        end if
        entries.Push({title:"Disconnect media server", action:"disconnect"})
    end if
    if m.accountAvailable and m.token = ""
        entries.Push({title:"Sign in to Pleazyng", action:"signin"})
        entries.Push({title:"Create a Pleazyng account", action:"register"})
    else if m.token <> ""
        entries.Push({title:"Check lifetime access", action:"state"})
        entries.Push({title:"Sign out of Pleazyng", action:"logout"})
        if m.giftEnabled then entries.Push({title:"Gift lifetime access through Roku Pay", action:"gift"})
        if RokuPayCandidate() and m.registry.Exists("order")
            entries.Push({title:"Check a Roku Pay gift", action:"recover"})
        end if
    end if
    ShowMenu("Pleazyng", message, entries, "home")
end sub

sub OnMenuSelection(event as object)
    index = event.GetData()
    if m.request <> invalid or m.storeBusy or index < 0 or index >= m.entries.Count() then return
    entry = m.entries[index]
    action = entry.action
    if action = "jellyfin"
        m.pendingSource = "jellyfin"
        Prompt("server", "Jellyfin HTTPS server")
    else if action = "emby"
        m.pendingSource = "emby"
        Prompt("server", "Emby HTTPS server")
    else if action = "plex"
        m.pendingSource = "plex"
        Prompt("plexServer", "Plex HTTPS server")
    else if action = "quality"
        m.highBitrate = not m.highBitrate
        ShowHome("Applies to the next Jellyfin or Emby video. Use 8 Mbps if playback buffers.")
    else if action = "disconnect"
        m.highBitrate = false
        m.mediaToken = ""
        m.server = ""
        ShowHome("Media server disconnected.")
    else if action = "plexSection"
        m.plexSection = entry.id
        LoadLibrary(0)
    else if action = "plexPlay"
        PlayVideo(m.server + entry.part, "mp4", m.mediaToken)
    else if action = "stream"
        Prompt("stream", "HTTPS MP4 or HLS URL")
    else if action = "steam"
        Prompt("steam", "HTTPS Steam gateway invitation")
    else if action = "moonlight"
        Prompt("moonlight", "HTTPS Moonlight gateway invitation")
    else if action = "privatePair"
        StartPrivatePairing()
    else if action = "forgetPrivate"
        if RokuPrivateForgetProfile()
            m.privateProfile = invalid
            ShowHome("The encrypted private connection was forgotten.")
        else
            ShowHome("Roku could not remove the saved private connection.")
        end if
    else if action = "privateJellyfin" or action = "privateEmby" or action = "privatePlex"
        if not RokuPrivateValidProfile(m.privateProfile)
            ShowHome("The saved connection could not be opened. Pair it again or forget it.")
            return
        end if
        m.pendingServer = m.privateProfile.server
        if action = "privateJellyfin"
            m.pendingSource = "jellyfin"
            Prompt("mediaUser", "Jellyfin user name")
        else if action = "privateEmby"
            m.pendingSource = "emby"
            Prompt("mediaUser", "Emby user name")
        else
            m.pendingSource = "plex"
            m.mediaSource = "plex"
            Prompt("plexToken", "Plex server access token")
        end if
    else if action = "podcast"
        Prompt("podcast", "Public HTTPS RSS feed URL")
    else if action = "audio"
        Prompt("audio", "HTTPS MP3, M4A or M4B URL")
    else if action = "episodes"
        ShowEpisodes("")
    else if action = "audioEpisode"
        PlayAudio(entry)
    else if action = "audioToggle"
        ToggleAudio()
    else if action = "audioBack"
        SeekAudio(-15)
    else if action = "audioForward"
        SeekAudio(30)
    else if action = "audioStop"
        LeaveAudio("")
    else if action = "library"
        if m.mediaSource = "plex"
            SendRequest("plexSections", m.server + "/library/sections", invalid, MediaHeaders(m.mediaToken))
        else
            LoadLibrary(0)
        end if
    else if action = "next"
        LoadLibrary(m.mediaPage + 1)
    else if action = "previous"
        LoadLibrary(m.mediaPage - 1)
    else if action = "play"
        bitrate = "8000000"
        if m.highBitrate then bitrate = "24000000"
        PlayVideo(m.server + "/Videos/" + entry.id + "/master.m3u8?MediaSourceId=" + entry.id + "&VideoCodec=h264&AudioCodec=aac&VideoBitrate=" + bitrate, "hls", m.mediaToken)
    else if action = "signin" or action = "register"
        m.accountAction = action
        Prompt("handle", "Pleazyng account name")
    else if action = "state" or action = "logout"
        AccountRequest(action, invalid)
    else if action = "gift"
        if m.registry.Exists("order")
            RecoverGift()
        else
            Prompt("email", "Gift recipient email")
        end if
    else if action = "recover"
        RecoverGift()
    else if action = "home"
        ShowHome("")
    end if
end sub

sub Prompt(field as string, title as string)
    m.promptField = field
    dialog = CreateObject("roSGNode", "KeyboardDialog")
    dialog.title = title
    dialog.buttons = ["Continue", "Cancel"]
    if field = "passphrase" or field = "mediaPassword" or field = "plexToken"
        dialog.keyboard.textEditBox.secureMode = true
    end if
    dialog.ObserveField("buttonSelected", "OnPrompt")
    m.top.dialog = dialog
end sub

sub OnPrompt(event as object)
    dialog = event.GetRoSGNode()
    input = dialog.text
    dialog.text = ""
    m.top.dialog = invalid
    if event.GetData() <> 0 then
        m.email = ""
        return
    end if
    field = m.promptField
    if field = "server" or field = "plexServer"
        base = input.Trim()
        if not IsServerOrigin(base) then
            ShowHome("Enter an HTTPS server without a query string or credentials.")
            return
        end if
        if Right(base, 1) = "/" then base = Left(base, Len(base) - 1)
        m.pendingServer = base
        if field = "plexServer"
            Prompt("plexToken", "Plex server access token")
        else
            Prompt("mediaUser", "Media server user name")
        end if
    else if field = "plexToken"
        token = input.Trim()
        if not RokuID(token, 256) then
            ShowHome("Enter a valid Plex access token.")
            return
        end if
        m.pendingToken = token
        SendRequest("plexLogin", m.pendingServer + "/library/sections", invalid, PlexHeaders(token))
    else if field = "mediaUser"
        m.mediaUser = input.Trim()
        Prompt("mediaPassword", "Media server password")
    else if field = "mediaPassword"
        SendRequest("mediaLogin", m.pendingServer + "/Users/AuthenticateByName", {Username:m.mediaUser, Pw:input}, MediaHeaders(""))
    else if field = "handle"
        m.handle = input.Trim()
        Prompt("passphrase", "Pleazyng passphrase")
    else if field = "passphrase"
        AccountRequest(m.accountAction, {handle:m.handle, password:input})
    else if field = "email"
        m.email = input.Trim()
        Prompt("confirm", "Confirm the gift recipient email")
    else if field = "confirm"
        if not m.giftEnabled or input.Trim() <> m.email
            m.email = ""
            ShowHome("Enter the same recipient email twice.")
            return
        end if
        AccountRequest("gift-order", {email:m.email, confirm:input.Trim()})
        m.email = ""
    else if field = "podcast"
        url = input.Trim()
        if not IsPublicAudioURL(url)
            ShowHome("Enter a valid public HTTPS RSS feed URL.")
            return
        end if
        SendRequest("podcast", url, invalid, {})
    else if field = "audio"
        url = input.Trim()
        if not IsPublicAudioURL(url)
            ShowHome("Enter an HTTPS MP3, M4A or M4B URL.")
            return
        end if
        extension = LCase(url.Tokenize("?")[0])
        if not CreateObject("roRegex", "[.](mp3|m4a|m4b)$", "i").IsMatch(extension)
            ShowHome("Enter an HTTPS MP3, M4A or M4B URL.")
            return
        end if
        format = "mp3"
        if Right(extension, 4) <> ".mp3" then format = "mp4"
        PlayAudio({title:"Audio stream", url:url, format:format})
    else if field = "stream"
        url = input.Trim()
        if not IsStreamURL(url)
            ShowHome("Enter a valid HTTPS MP4 or HLS URL.")
            return
        end if
        format = "mp4"
        if Instr(1, LCase(url.Tokenize("?")[0]), ".m3u8") > 0 then format = "hls"
        PlayVideo(url, format, "")
    else if field = "steam" or field = "moonlight"
        StartSteamGame(input.Trim(), field)
    end if
end sub

function IsServerOrigin(value as string) as boolean
    if Len(value) > 384 then return false
    return CreateObject("roRegex", "^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[A-Za-z0-9_/-]*)?$", "").IsMatch(value)
end function

function IsStreamURL(value as string) as boolean
    if Len(value) > 1800 then return false
    return CreateObject("roRegex", "^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/[^[:space:]]*[.](mp4|m3u8)([?][^[:space:]]*)?$", "i").IsMatch(value)
end function

function PlexHeaders(token as string) as object
    return {"Accept":"application/json", "X-Plex-Token":token, "X-Plex-Client-Identifier":"Pleazyng-Roku", "X-Plex-Product":"Pleazyng"}
end function

function MediaHeaders(token as string) as object
    if token <> "" and m.mediaSource = "plex" then return PlexHeaders(token)
    headers = {"X-Emby-Authorization":"MediaBrowser Client=" + Chr(34) + "Pleazyng" + Chr(34) + ", Device=" + Chr(34) + "Roku" + Chr(34) + ", DeviceId=" + Chr(34) + "PleazyngRoku" + Chr(34) + ", Version=" + Chr(34) + "0.1" + Chr(34)}
    if token <> "" then headers["X-Emby-Token"] = token
    return headers
end function

sub AccountRequest(operation as string, body as dynamic)
    if operation <> "capabilities" and operation <> "state" and body = invalid then body = {}
    headers = {}
    if m.token <> "" then headers.Authorization = "Bearer " + m.token
    SendRequest(operation, RokuBillingOrigin() + "/account/v1/" + operation + "?store=roku", body, headers)
end sub

sub SendRequest(operation as string, url as string, body as dynamic, headers as object)
    if m.request <> invalid then return
    originalUrl = url
    certificatePath = ""
    mapped = RokuPrivateMapURL(m.privateProfile, originalUrl)
    if mapped.matched
        if mapped.blocked
            m.status.text = "This saved server is locked until its private connection is repaired or forgotten."
            return
        end if
        certificatePath = RokuPrivateCertificatePath(m.privateProfile)
        if certificatePath = ""
            m.status.text = "The private gateway certificate is unavailable. Pair the connection again."
            return
        end if
        headers = RokuPrivateHeaders(headers, m.privateProfile, originalUrl)
        url = mapped.url
    end if
    m.request = CreateObject("roSGNode", "ApiTask")
    m.request.ObserveField("result", "OnResponse")
    m.request.request = {operation:operation, url:url, body:body, headers:headers, certificatePath:certificatePath}
    m.request.control = "RUN"
    m.status.text = "Working…"
end sub

sub LoadLibrary(page as integer)
    if m.mediaToken = "" or page < 0 then return
    m.mediaPage = page
    offset = (page * 6).ToStr()
    if m.mediaSource = "plex"
        headers = PlexHeaders(m.mediaToken)
        headers["X-Plex-Container-Start"] = offset
        headers["X-Plex-Container-Size"] = "6"
        SendRequest("plexLibrary", m.server + "/library/sections/" + m.plexSection + "/all", invalid, headers)
        return
    end if
    endpoint = "/Items?userId=" + m.mediaUserId + "&Recursive=true&IncludeItemTypes=Movie,Episode,Video&SortBy=DateCreated&SortOrder=Descending&Limit=6&StartIndex=" + offset
    SendRequest("library", m.server + endpoint, invalid, MediaHeaders(m.mediaToken))
end sub

sub OnResponse(event as object)
    result = event.GetData()
    m.request.UnobserveField("result")
    m.request = invalid
    data = result.data
    operation = result.operation
    if result.status <> 200 and result.status <> 204
        if operation = "plexLogin" then m.pendingToken = ""
        if operation = "podcast"
            m.status.text = "The podcast feed could not be reached."
        else if operation = "capabilities"
            ShowHome("Media playback is available. Pleazyng account service is temporarily unavailable.")
        else
            m.status.text = "The request could not be completed. You can retry without making another purchase."
        end if
        return
    end if
    if operation = "podcast"
        if data = invalid
            m.status.text = "This feed could not be read."
        else
            m.episodes = data
            ShowEpisodes("")
        end if
    else if operation = "capabilities"
        m.accountAvailable = data <> invalid and data.available = true
        m.giftEnabled = RokuPayCandidate() and m.accountAvailable and data.nativeGift = true
        ShowHome("")
    else if operation = "signin" or operation = "register"
        if data = invalid or not RokuID(data.token, 64) then return
        if not RokuID(data.accountId, 36) then return
        m.token = data.token
        m.registry = CreateObject("roRegistrySection", "Gift-" + data.accountId)
        ShowHome("Signed in to Pleazyng.")
    else if operation = "logout"
        m.token = ""
        m.registry = invalid
        ShowHome("Signed out.")
    else if operation = "state"
        if data <> invalid and data.owned = true
            ShowHome("This account has lifetime access.")
        else
            ShowHome("This account has no lifetime access.")
        end if
    else if operation = "mediaLogin"
        if data = invalid or data.User = invalid or not RokuID(data.User.Id, 64) or not RokuID(data.AccessToken, 256)
            ShowHome("The server did not return a usable session.")
            return
        end if
        m.server = m.pendingServer
        m.mediaSource = m.pendingSource
        m.mediaUserId = data.User.Id
        m.mediaToken = data.AccessToken
        LoadLibrary(0)
    else if operation = "plexLogin" or operation = "plexSections"
        if data = invalid or data.MediaContainer = invalid
            m.pendingToken = ""
            ShowHome("Plex did not return a usable library.")
            return
        end if
        if operation = "plexLogin"
            m.server = m.pendingServer
            m.mediaToken = m.pendingToken
            m.pendingToken = ""
            m.mediaSource = "plex"
        end if
        entries = []
        sections = data.MediaContainer.Directory
        if sections <> invalid
            for each section in sections
                if section.type = "movie" and RokuID(section.key, 12) and section.title <> invalid
                    entries.Push({title:section.title, action:"plexSection", id:section.key})
                end if
            end for
        end if
        label = "MP4 movies compatible with this Roku can play directly."
        if entries.Count() = 0 then label = "No Plex movie libraries were returned."
        entries.Push({title:"Back to Pleazyng", action:"home"})
        ShowMenu("Plex libraries", label, entries, "library")
    else if operation = "plexLibrary"
        if data = invalid or data.MediaContainer = invalid then return
        entries = []
        videos = data.MediaContainer.Metadata
        if videos <> invalid
            for each video in videos
                part = PlexMP4Part(video)
                if part <> "" and video.title <> invalid then entries.Push({title:video.title, action:"plexPlay", part:part})
            end for
        end if
        if m.mediaPage > 0 then entries.Push({title:"Previous page", action:"previous"})
        if videos <> invalid and videos.Count() = 6 then entries.Push({title:"Next page", action:"next"})
        entries.Push({title:"Back to Plex libraries", action:"library"})
        ShowMenu("Plex movies", "Showing direct-play MP4 movies.", entries, "library")
    else if operation = "library"
        if data = invalid or data.Items = invalid then return
        entries = []
        for each item in data.Items
            if RokuID(item.Id, 64) and item.Name <> invalid
                entries.Push({title:item.Name, id:item.Id, action:"play"})
            end if
        end for
        if m.mediaPage > 0 then entries.Push({title:"Previous page", action:"previous"})
        if data.Items.Count() = 6 then entries.Push({title:"Next page", action:"next"})
        entries.Push({title:"Back to Pleazyng", action:"home"})
        label = ""
        if data.Items.Count() = 0 then label = "No videos on this page."
        ShowMenu("Media library", label, entries, "library")
    else if operation = "gift-order"
        StartRokuPay(data)
    else if operation = "gift-purchase"
        if data <> invalid and data.pending = true
            ShowHome("Roku is still confirming this gift. Check it again later.")
        else
            ClearGift()
            if data <> invalid and data.revoked = true
                ShowHome("This gift purchase was refunded or revoked.")
            else
                ShowHome("Gift verified. The recipient’s claim email is queued.")
            end if
        end if
    else if operation = "gift-status"
        if data <> invalid and m.registry.Exists("order") and data.order = m.registry.Read("order") and (data.status = "fulfilled" or data.status = "revoked")
            ClearGift()
            if data.status = "fulfilled"
                ShowHome("Gift verified. The recipient’s claim email is queued.")
            else
                ShowHome("This gift purchase was refunded or revoked.")
            end if
        else if m.registry.Exists("order")
            m.storeBusy = true
            m.store.command = "getAllPurchases"
        else
            ShowHome("No pending gift to recover.")
        end if
    end if
end sub

function PlexMP4Part(video as object) as string
    if video.Media = invalid then return ""
    for each media in video.Media
        if media.container = "mp4" and media.Part <> invalid
            for each part in media.Part
                if part.key <> invalid and CreateObject("roRegex", "^/library/parts/[A-Za-z0-9_./-]+[.]mp4$", "i").IsMatch(part.key)
                    if Instr(1, part.key, "..") = 0 then return part.key
                end if
            end for
        end if
    end for
    return ""
end function

function RokuID(value as dynamic, maxLength as integer) as boolean
    if value = invalid or GetInterface(value, "ifString") = invalid then return false
    if Len(value) = 0 or Len(value) > maxLength then return false
    return CreateObject("roRegex", "^[A-Za-z0-9_-]+$", "").IsMatch(value)
end function

sub PlayVideo(url as string, format as string, token as string)
    originalUrl = url
    certificatePath = ""
    mapped = RokuPrivateMapURL(m.privateProfile, originalUrl)
    if mapped.matched
        if mapped.blocked
            m.status.text = "This saved server is locked until its private connection is repaired or forgotten."
            return
        end if
        certificatePath = RokuPrivateCertificatePath(m.privateProfile)
        if certificatePath = ""
            m.status.text = "The private gateway certificate is unavailable. Pair the connection again."
            return
        end if
        url = mapped.url
    end if
    item = CreateObject("roSGNode", "ContentNode")
    item.url = url
    item.streamFormat = format
    headers = MediaHeaders(token)
    if mapped.matched
        headers = RokuPrivateHeaders(headers, m.privateProfile, originalUrl)
        item.HttpCertificatesFile = certificatePath
        item.HttpHeaders = RokuPrivateHeaderArray(headers)
    else
        item.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
        item.HttpHeaders = RokuPrivateHeaderArray(headers)
    end if
    m.player.content = item
    m.player.visible = true
    m.player.SetFocus(true)
    m.player.control = "play"
end sub

sub StopVideo()
    m.player.control = "stop"
    m.player.visible = false
    m.menu.SetFocus(true)
end sub

sub StartPrivatePairing()
    m.privatePairTask.cancel = false
    m.privatePairTask.pairCode = ""
    m.privatePairTask.pairId = ""
    m.privatePairTask.status = "Opening a one-time local listener…"
    m.privatePairTask.result = {}
    m.privatePairOverlay.visible = true
    m.privatePairHeading.text = "Pair a private connection"
    m.privatePairInstructions.text = "Scan this code in Pleazyng on your phone. Compare the short code on both screens before sharing a route. The code works once, expires after three minutes, and is encrypted for this Roku."
    m.privatePairCodeNode.text = ""
    m.privatePairStatus.text = "Opening a one-time local listener…"
    m.privatePairTask.control = "RUN"
end sub

sub StopPrivatePairing()
    m.privatePairTask.cancel = true
    m.privatePairTask.control = "STOP"
    m.privatePairOverlay.visible = false
end sub

sub OnPrivatePairCode(event as object)
    code = event.GetData()
    if code <> invalid and code <> ""
        m.privatePairCodeNode.text = code
        pairId = m.privatePairTask.pairId
        if pairId <> invalid and Len(pairId) >= 8
            shortId = UCase(Left(pairId, 4) + "-" + Mid(pairId, 5, 4))
            m.privatePairStatus.text = "Confirm code " + shortId + " on your phone. Keep this screen open."
        else
            m.privatePairStatus.text = "Waiting for your phone. Keep this screen open."
        end if
    end if
end sub

sub OnPrivatePairStatus(event as object)
    value = event.GetData()
    if value <> invalid and value <> "" then m.privatePairStatus.text = value
end sub

sub OnPrivatePairResult(event as object)
    result = event.GetData()
    m.privatePairOverlay.visible = false
    m.privatePairTask.cancel = true
    if result <> invalid and result.ok = true
        m.privateProfile = RokuPrivateLoadProfile()
    end if
    message = "Pairing failed. Open a new code to try again."
    if result <> invalid and result.message <> invalid then message = result.message
    ShowHome(message)
end sub

function RokuPrivateHeaderArray(headers as object) as object
    result = []
    for each key in headers
        result.Push(key + ": " + headers[key])
    end for
    return result
end function

sub OnPlayerState(event as object)
    if event.GetData() = "error" or event.GetData() = "finished"
        StopVideo()
        if event.GetData() = "error" then m.status.text = "Playback failed. Check your server or stream format."
    end if
end sub

sub StartRokuPay(data as dynamic)
    if not m.giftEnabled or data = invalid or not RokuID(data.order, 36) or not RokuID(data.sku, 128) or data.price <> "2.99"
        ShowHome("Roku Pay checkout is unavailable.")
        return
    end if
    if not m.registry.Write("order", data.order) or not m.registry.Write("sku", data.sku) or not m.registry.Flush()
        ShowHome("Could not save this order for recovery.")
        return
    end if
    m.storeBusy = true
    item = {orderType:"TVOD", sku:data.sku, contentKey:data.order, title:"Pleazyng lifetime gift", price:data.price, originalPrice:data.price, qty:1}
    m.store.request = {command:"DoOrder", context:{id:data.order}, params:{version:2, orderItems:[item]}}
end sub

sub OnRokuPay(event as object)
    result = event.GetData()
    if not m.storeBusy or result = invalid or LCase(result.command) <> "doorder" then return
    m.storeBusy = false
    if result.context = invalid or result.context.id <> m.registry.Read("order")
        ShowHome("Roku Pay returned an unexpected order. Check the gift before retrying.")
        return
    end if
    if result.status <> 1 or result.result = invalid or result.result.status <> 1 or result.result.purchases = invalid
        ShowHome("Roku did not confirm this gift. Check the gift before trying again.")
        return
    end if
    if result.result.purchases.Count() <> 1
        ShowHome("Roku returned an unexpected purchase. Check the gift before retrying.")
        return
    end if
    item = result.result.purchases[0]
    if item.sku = m.registry.Read("sku") and item.qty = 1 and RokuID(item.purchaseId, 128)
        m.registry.Write("receipt", item.purchaseId)
        m.registry.Flush()
        AccountRequest("gift-purchase", {receipt:item.purchaseId})
    end if
end sub

sub RecoverGift()
    if RokuID(m.registry.Read("receipt"), 128)
        AccountRequest("gift-purchase", {receipt:m.registry.Read("receipt")})
    else
        AccountRequest("gift-status", {})
    end if
end sub

sub OnRokuHistory(event as object)
    if not m.storeBusy or m.registry = invalid or not m.registry.Exists("order") then return
    m.storeBusy = false
    response = event.GetData()
    if response <> invalid and response.status = 1 and response.GetChildCount() > 0
        for each item in response.GetChildren(response.GetChildCount(), 0)
            if item.HasField("externalCode") and item.externalCode = m.registry.Read("order") and RokuID(item.purchaseId, 128)
                m.registry.Write("receipt", item.purchaseId)
                m.registry.Flush()
                AccountRequest("gift-purchase", {receipt:item.purchaseId})
                return
            end if
        end for
    end if
    ShowHome("No matching receipt was returned. Keep this order until Roku confirms its status.")
end sub

sub ClearGift()
    m.registry.Delete("order")
    m.registry.Delete("sku")
    m.registry.Delete("receipt")
    m.registry.Flush()
end sub

function OnKeyEvent(key as string, press as boolean) as boolean
    if m.privatePairOverlay.visible
        if press and key = "back"
            StopPrivatePairing()
            ShowHome("Pairing cancelled.")
        end if
        return true
    end if
    if m.steamGame <> invalid and m.screen = "steam"
        if key = "back"
            if press then StopSteamGame()
            return true
        end if
        if m.steamKeys.DoesExist(key)
            m.steamPressed[key] = press
            buttons = 0
            for each name in m.steamKeys
                if m.steamPressed[name] = true then buttons = buttons + m.steamKeys[name]
            end for
            m.steamGame.buttons = buttons
            return true
        end if
        return false
    end if
    if not press then return false
    if m.audioCurrent <> invalid
        if key = "play"
            ToggleAudio()
            return true
        else if key = "back"
            LeaveAudio("")
            return true
        end if
    end if
    if key <> "back" then return false
    if m.player.visible
        StopVideo()
        return true
    end if
    if m.screen <> "home"
        ShowHome("")
        return true
    end if
    return false
end function

sub StartSteamGame(invitation as string, mode as string)
    if m.steamGame <> invalid then return
    provider = "Steam"
    if mode = "moonlight" then provider = "Moonlight"
    match = CreateObject("roRegex", "^(https://[A-Za-z0-9.-]+(:[0-9]{1,5})?)(/moonlight|/)?#([A-Fa-f0-9]{64})$", "i").Match(invitation)
    if match.Count() <> 5
        ShowHome("Enter the HTTPS invitation from your Pleazyng " + provider + " gateway.")
        return
    end if
    if not IsServerOrigin(match[1]) or (mode = "steam" and LCase(match[3]) = "/moonlight")
        ShowHome("Enter the HTTPS invitation from your Pleazyng " + provider + " gateway.")
        return
    end if
    if m.audioCurrent <> invalid then LeaveAudio("")
    m.steamKeys = {up:2048, down:4096, left:8192, right:16384, OK:1, play:64, replay:2, rev:512, fwd:1024}
    m.steamPressed = {}
    m.steamSequence = invalid
    m.steamGame = CreateObject("roSGNode", "SteamGameTask")
    m.steamGame.ObserveField("frame", "OnSteamFrame")
    m.steamGame.ObserveField("result", "OnSteamFinished")
    m.steamGame.sound1 = m.top.FindNode("steamSound1")
    m.steamGame.sound2 = m.top.FindNode("steamSound2")
    m.steamGame.invite = {origin:match[1], key:match[4], mode:mode}
    m.screen = "steam"
    m.spotlight.visible = false
    m.menu.visible = false
    m.heading.visible = false
    m.status.text = "Connecting to the " + provider + " gateway. Back disconnects."
    m.top.SetFocus(true)
    m.steamGame.control = "RUN"
end sub

sub OnSteamFrame(event as object)
    if m.screen <> "steam" or m.steamGame = invalid then return
    frame = event.GetData()
    m.steamSequence = frame.sequence
    m.steamFrame.uri = frame.uri
end sub

sub OnSteamPictureLoaded()
    if m.screen = "steam" and m.steamGame <> invalid and m.steamFrame.loadStatus = "ready" and m.steamSequence <> invalid
        m.steamFrame.visible = true
        m.status.text = ""
        m.steamGame.presented = m.steamSequence
    end if
end sub

sub StopSteamGame()
    m.steamGame.buttons = 0
    m.steamGame.quit = true
    m.steamFrame.visible = false
    m.steamFrame.uri = ""
    m.spotlight.visible = true
    m.menu.visible = true
    m.heading.visible = true
    ShowHome("Game disconnected.")
end sub

sub OnSteamFinished(event as object)
    if m.screen = "steam"
        StopSteamGame()
        result = event.GetData()
        if result <> "" then ShowHome(result)
    end if
    m.steamGame = invalid
end sub

function IsPublicAudioURL(value as string) as boolean
    if Len(value) < 10 or Len(value) > 1800 then return false
    return CreateObject("roRegex", "^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/[^[:space:]#]*$", "i").IsMatch(value)
end function

sub ShowEpisodes(message as string)
    entries = []
    for each episode in m.episodes
        entries.Push(episode)
    end for
    if entries.Count() = 0 and message = "" then message = "This feed has no HTTPS MP3 episodes."
    entries.Push({title:"Back to Pleazyng", action:"home"})
    ShowMenu("Podcast episodes", message, entries, "episodes")
end sub

sub PlayAudio(entry as object)
    m.audioReturn = m.screen
    m.audioCurrent = entry
    m.audioResume = m.audioPositions.Lookup(entry.url)
    if m.audioPositions.Count() > 200 then m.audioPositions = {}
    node = CreateObject("roSGNode", "ContentNode")
    node.url = entry.url
    node.streamFormat = entry.format
    node.httpCertificatesFile = "common:/certs/ca-bundle.crt"
    m.audio.content = node
    entries = [
        {title:"Play / pause", action:"audioToggle"},
        {title:"Back 15 seconds", action:"audioBack"},
        {title:"Forward 30 seconds", action:"audioForward"},
        {title:"Stop listening", action:"audioStop"}
    ]
    ShowMenu(entry.title, "Opening audio…", entries, "listening")
    m.audio.control = "play"
end sub

sub ToggleAudio()
    if m.audio.state = "playing"
        m.audio.control = "pause"
    else if m.audio.state = "paused"
        m.audio.control = "resume"
    end if
end sub

sub SeekAudio(seconds as integer)
    if m.audio.state <> "playing" and m.audio.state <> "paused" then return
    position = m.audio.position
    if position = invalid then return
    target = position + seconds
    if target < 0 then target = 0
    if m.audio.duration > 0 and target > m.audio.duration then target = m.audio.duration
    m.audio.seek = target
end sub

sub LeaveAudio(message as string)
    if m.audioCurrent = invalid then return
    if m.audio.state = "finished"
        m.audioPositions.Delete(m.audioCurrent.url)
    else if m.audio.position <> invalid and m.audio.position > 0
        m.audioPositions[m.audioCurrent.url] = m.audio.position
    end if
    m.audioCurrent = invalid
    m.audioResume = invalid
    m.audio.control = "stop"
    if m.audioReturn = "episodes"
        ShowEpisodes(message)
    else
        ShowHome(message)
    end if
end sub

sub OnAudioState(event as object)
    if m.audioCurrent = invalid then return
    state = event.GetData()
    if state = "playing"
        if m.audioResume <> invalid
            m.audio.seek = m.audioResume
            m.audioResume = invalid
        end if
        m.status.text = "Playing"
    else if state = "paused"
        m.status.text = "Paused"
    else if state = "finished"
        LeaveAudio("Finished listening.")
    else if state = "error"
        LeaveAudio("Audio playback failed. Check the stream and try again.")
    end if
end sub
