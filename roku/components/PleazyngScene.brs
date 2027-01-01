sub Init()
    m.menu = m.top.FindNode("menu")
    m.heading = m.top.FindNode("heading")
    m.status = m.top.FindNode("status")
    m.player = m.top.FindNode("player")
    RoomInit()
    m.highBitrate = false
    m.gameSettings = CreateObject("roRegistrySection", "GameSettings")
    InitGames()
    m.nextCaption=""
    m.gameHD = m.gameSettings.Read("video") = "720p"
    m.steamFrame = m.top.FindNode("steamFrame")
    m.steamFrame.ObserveField("loadStatus", "OnSteamPictureLoaded")
    m.steamGame = invalid
    m.audio = m.top.FindNode("audio")
    m.audio.ObserveField("state", "OnAudioState")
    m.audioCurrent = invalid
    m.audioPositions = {}
    m.videoCheckpoints = {}
    m.videoRow = -1
    m.episodes = []
    m.offlineTask = invalid
    LoadSavedMedia()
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
    m.videoReports = []
    m.musicScrobbles = []
    m.musicScrobbleTask = invalid
    m.musicStarPending = invalid
    m.musicTargetStarred = false
    m.player.ObserveField("position", "OnVideoPosition")
    m.player.ObserveField("state", "OnPlayerState")
    m.player.ObserveField("currentAudioTrack", "OnResumeAudioTrack")
    ResetResumeAudio()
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
    m.musicQuery = ""
    m.request = invalid
    ShowHome("Connect a media server or sign in to Pleazyng lifetime access.")
    AccountRequest("capabilities", invalid)
end sub

function MenuTitle(entry as object) as string
    if entry.completed = true then return "✓ " + entry.title
    return entry.title
end function

function MediaNumber(value as dynamic) as double
    if value = invalid then return 0
    if GetInterface(value, "ifString") <> invalid then return Val(value)
    if GetInterface(value, "ifToStr") <> invalid then return Val(value.ToStr())
    return 0
end function

function VideoTimeValid(value as dynamic) as boolean
    kind = Type(value)
    return kind = "Integer" or kind = "roInt" or kind = "LongInteger" or kind = "roLongInteger" or kind = "Double" or kind = "roDouble" or kind = "Float" or kind = "roFloat"
end function

function VideoResumeSeconds(position as dynamic, duration as dynamic, units as integer) as float
    if not VideoTimeValid(position) or not VideoTimeValid(duration) then return 0
    if position <= 0 or position >= duration then return 0
    return position / units
end function

sub SetVideoDuration(entry as object, total as dynamic, selected as dynamic, units as integer)
    if not VideoTimeValid(selected) then selected = total
    if not VideoTimeValid(selected) then return
    entry.lengthSeconds = selected / units
    if VideoTimeValid(total) and total > 0
        if not SameVideoLength(total, selected, units) then entry.resumeSeconds = 0
    end if
    if entry.resumeSeconds >= entry.lengthSeconds then entry.resumeSeconds = 0
end sub

function VideoCheckpointKey(entry as object) as string
    if entry.sourceId <> invalid then return entry.mediaKey + ":" + entry.sourceId
    return entry.mediaKey
end function

sub ApplyVideoCheckpoint(entry as object, checkpoints as object)
    saved = checkpoints.Lookup(VideoCheckpointKey(entry))
    if saved = invalid then return
    seconds = saved.seconds
    if entry.lengthSeconds <> invalid and entry.lengthSeconds > 0
        if seconds >= entry.lengthSeconds then return
        if saved.duration <> invalid and saved.duration > 0
            if not SameVideoLength(entry.lengthSeconds, saved.duration, 1) then return
        end if
    end if
    if seconds > 0 and entry.multipart = true then return
    entry.resumeSeconds = seconds
    entry.completed = (seconds = 0)
end sub

sub SaveVideoCheckpoint(entry as object, checkpoints as object, position as float, duration as float)
    if entry.multipart = true or entry.mediaKey = invalid then return
    if position < 1 or position >= duration then return
    if entry.lengthSeconds <> invalid and entry.lengthSeconds > 0
        if position >= entry.lengthSeconds or not SameVideoLength(entry.lengthSeconds, duration, 1) then return
    end if
    checkpoints[VideoCheckpointKey(entry)] = {seconds:Int(position), duration:duration}
    ApplyVideoCheckpoint(entry, checkpoints)
end sub

function MediaCompleted(data as dynamic, duration as dynamic, plex as boolean) as boolean
    if data = invalid then return false
    if plex
        played = MediaNumber(data.viewCount) > 0
        position = MediaNumber(data.viewOffset)
    else
        played = data.Played = true
        if data.Played = invalid then played = MediaNumber(data.PlayCount) > 0
        position = MediaNumber(data.PlaybackPositionTicks)
    end if
    total = MediaNumber(duration)
    return played and (position <= 0 or (total > 0 and position >= total))
end function

sub ShowMenu(heading as string, message as string, entries as object, screen as string)
    m.screen = screen
    m.entries = entries
    m.heading.text = heading
    m.status.text = message
    content = CreateObject("roSGNode", "ContentNode")
    for each entry in entries
        row = content.CreateChild("ContentNode")
        row.title = MenuTitle(entry)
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
    m.selection.text = MenuTitle(m.entries[index])
end sub

sub ShowHome(message as string)
    m.dvr = invalid
    entries = [{title:"Connect to Jellyfin", action:"jellyfin"}, {title:"Connect to Emby", action:"emby"}, {title:"Connect a Plex server", action:"plex"}, {title:"Connect to OpenSubsonic music", action:"openSubsonic"}, {title:"Play an HTTPS MP4 or HLS stream", action:"stream"}]
    entries.Push({title:"Saved media and playlists", action:"saved"})
    entries.Push({title:"Read an HTTPS text file", action:"textBook"})
    if m.nextCaption=""
        entries.Push({title:"Add subtitles to next public video",action:"setCaption"})
    else
        entries.Push({title:"Cancel external subtitles",action:"clearCaption"})
    end if
    if m.roomPlan = invalid
        entries.Push({title:"Watch Together", action:"roomMenu"})
    else
        entries.Push({title:"Cancel Watch Together for next video", action:"roomCancel"})
    end if
    entries.Push({title:"Browse an RSS or Atom podcast feed", action:"podcast"})
    entries.Push({title:"Listen to an HTTPS audio file", action:"audio"})
    entries.Push({title:"Saved games",action:"gamesHome"})
    entries.Push({title:"Play Steam Remote Play", action:"steam"})
    entries.Push({title:"Play Moonlight", action:"moonlight"})
    gameQuality = "360p"
    if m.gameHD then gameQuality = "720p"
    entries.Push({title:"Game streaming quality  •  " + gameQuality, action:"gameQuality"})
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
        if m.mediaSource = "opensubsonic"
            entries.Push({title:"Search OpenSubsonic music", action:"musicSearch"})
        else
            entries.Push({title:"Browse connected library", action:"library"})
        end if
        if m.mediaSource <> "opensubsonic" and m.mediaSource <> "plex"
            entries.Push({title:"Music", action:"musicPage", page:0})
            entries.Push({title:"TV guide", action:"dvrGuide"})
            entries.Push({title:"Scheduled recordings", action:"dvrTimers"})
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
    if Left(action, 5) = "games"
        SelectGameRow(entry)
    else if Left(action, 5) = "cache"
        SelectOffline(entry)
    else if Left(action, 4) = "room"
        SelectRoom(entry)
    else if Left(action, 3) = "dvr"
        SelectDvr(entry)
    else if Left(action, 4) = "save"
        SelectSavedMedia(entry)
    else if action = "channelVideo"
        PlayVideo(entry.url, entry.format, "")
    else if action = "jellyfin"
        m.pendingSource = "jellyfin"
        Prompt("server", "Jellyfin HTTPS server")
    else if action = "emby"
        m.pendingSource = "emby"
        Prompt("server", "Emby HTTPS server")
    else if action = "plex"
        m.pendingSource = "plex"
        Prompt("plexServer", "Plex HTTPS server")
    else if action = "openSubsonic"
        m.pendingSource = "opensubsonic"
        Prompt("openSubsonicServer", "OpenSubsonic HTTPS server")
    else if action = "quality"
        m.highBitrate = not m.highBitrate
        ShowHome("Applies to the next Jellyfin or Emby video. Use 8 Mbps if playback buffers.")
    else if action = "disconnect"
        m.highBitrate = false
        m.videoReports = []
        m.mediaToken = ""
        m.pendingToken = ""
        m.videoCheckpoints = {}
        m.server = ""
        m.musicRows = invalid
        m.musicQuery = ""
        ShowHome("Media server disconnected.")
    else if action = "musicPage"
        if entry.id <> invalid then m.plexSection = entry.id
        LoadMusic(entry.page)
    else if action = "musicSearch"
        m.musicMode = "search"
        m.musicTarget = ""
        m.musicTargetStarred = false
        Prompt("musicSearch", "Search artist, album, or track")
    else if action = "musicMode"
        if m.mediaSource <> "opensubsonic" or not SafeOpenSubsonicValue(entry.mode, 16) then return
        m.musicMode = entry.mode
        m.musicTarget = ""
        m.musicTargetStarred = false
        m.musicArtistName = ""
        m.musicAlbumArtist = ""
        m.musicQuery = ""
        LoadMusic(0)
    else if action = "musicArtist"
        if m.mediaSource <> "opensubsonic" or not SafeOpenSubsonicValue(entry.id, 2048) then return
        m.musicMode = "artist"
        m.musicTarget = entry.id
        m.musicTargetStarred = false
        m.musicArtistName = entry.title
        m.musicAlbumArtist = ""
        LoadMusic(0)
    else if action = "musicAlbum"
        if m.mediaSource <> "opensubsonic" or not SafeOpenSubsonicValue(entry.id, 2048) then return
        m.musicMode = "album"
        m.musicTarget = entry.id
        m.musicTargetStarred = false
        m.musicAlbumArtist = ""
        if GetInterface(entry.artist, "ifString") <> invalid then m.musicAlbumArtist = entry.artist
        LoadMusic(0)
    else if action = "musicPlaylist"
        if m.mediaSource <> "opensubsonic" or not SafeOpenSubsonicValue(entry.id, 2048) then return
        m.musicMode = "playlist"
        m.musicTarget = entry.id
        m.musicTargetStarred = false
        m.musicAlbumArtist = ""
        LoadMusic(0)
    else if action = "musicHome"
        if m.mediaSource <> "opensubsonic" then return
        m.musicMode = "home"
        m.musicTarget = ""
        m.musicTargetStarred = false
        m.musicRows = OpenSubsonicHomeRows()
        m.musicIndex = 0
        ShowMusic("Choose search or browse.")
    else if action = "musicTrack"
        StartMusic(index)
    else if action = "musicStarCurrent"
        ToggleOpenSubsonicStar()
    else if action = "musicStarTarget"
        ToggleOpenSubsonicTargetStar()
    else if action = "musicSkip"
        LeaveAudio("")
        StartMusic(entry.index)
    else if action = "plexSection"
        m.plexSection = entry.id
        LoadLibrary(0)
    else if action = "plexPlay"
        PlayVideo(m.server + entry.part, entry.format, m.mediaToken, index, entry.backup, entry.resumeSeconds)
    else if action = "textBook"
        Prompt("textBook","Public HTTPS .txt file up to 2 MiB")
    else if action = "setCaption"
        Prompt("setCaption","Public HTTPS .srt, .ttml or .dfxp file")
    else if action = "clearCaption"
        m.nextCaption=""
        ShowHome("External subtitles cleared.")
    else if action = "stream"
        Prompt("stream", "HTTPS MP4 or HLS URL")
    else if action = "gameQuality"
        m.gameHD = not m.gameHD
        quality = "360p"
        if m.gameHD then quality = "720p"
        if m.gameSettings.Write("video", quality) and m.gameSettings.Flush()
            ShowHome("Applies to the next Steam or Moonlight game. Choose 360p if video stutters.")
        else
            ShowHome("Quality changed for this session only.")
        end if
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
        Prompt("podcast", "Public HTTPS RSS or Atom feed URL")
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
        best = LibraryVideoChoice(entry, bitrate)
        if best = invalid
            m.status.text = "No compatible copy fits the bitrate limit. Server conversion is unavailable."
            return
        end if
        PlayVideo(m.server + best.path, best.format, m.mediaToken, index, best.backup, entry.resumeSeconds, best.sourceId)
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
    if field = "passphrase" or field = "mediaPassword" or field = "plexToken" or field = "openSubsonicKey" or field = "gamesInvite" or field = "steam" or field = "moonlight"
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
    field = m.promptField
    if event.GetData() <> 0 then
        m.email = ""
        if field = "openSubsonicServer" or field = "openSubsonicKey"
            m.pendingSource = ""
            m.pendingServer = ""
            m.pendingToken = ""
            ShowHome("")
        end if
        return
    end if
    if field = "clipDelay" or field = "clipDuration"
        OfflinePrompt(field, input.Trim())
    else if Left(field, 5) = "games"
        GamePrompt(field,input.Trim())
    else if Left(field, 4) = "room"
        RoomPrompt(field, input.Trim())
    else if Left(field, 4) = "save"
        SavedMediaPrompt(field, input.Trim())
    else if field = "server" or field = "plexServer" or field = "openSubsonicServer"
        base = input.Trim()
        if not IsServerOrigin(base) then
            ShowHome("Enter an HTTPS server without a query string or credentials.")
            return
        end if
        if Right(base, 1) = "/" then base = Left(base, Len(base) - 1)
        m.pendingServer = base
        if field = "plexServer"
            Prompt("plexToken", "Plex server access token")
        else if field = "openSubsonicServer"
            Prompt("openSubsonicKey", "OpenSubsonic API key")
        else
            Prompt("mediaUser", "Media server user name")
        end if
    else if field = "openSubsonicKey"
        key = input.Trim()
        if not SafeOpenSubsonicValue(key, 1800) or Instr(1, key, " ") > 0
            m.pendingSource = ""
            m.pendingServer = ""
            m.pendingToken = ""
            ShowHome("Enter a valid OpenSubsonic API key.")
            return
        end if
        m.pendingToken = key
        ping = m.pendingServer + "/rest/ping.view?apiKey=" + key.EncodeUriComponent() + "&v=1.16.1&c=Pleazyng-Roku&f=json"
        SendRequest("openSubsonicLogin", ping, invalid, {"Accept":"application/json"})
    else if field = "musicSearch"
        query = input.Trim()
        if not SafeOpenSubsonicValue(query, 200)
            ShowHome("Enter a search of up to 200 characters without control characters.")
            return
        end if
        m.musicQuery = query
        m.musicMode = "search"
        m.musicTarget = ""
        LoadMusic(0)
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
            ShowHome("Enter a valid public HTTPS RSS or Atom feed URL.")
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
    else if field="textBook" or field="setCaption"
        url=input.Trim()
        caption=field="setCaption"
        if not PublicDocument(url,caption)
            ShowHome("Use a direct public HTTPS file without a query or credentials.")
            return
        end if
        route=RokuPrivateMapURL(m.privateProfile,url)
        if route.matched
            ShowHome("Choose a public file outside the private connection.")
            return
        end if
        if caption
            m.nextCaption=url
            ShowHome("Open a public video and press * to choose External subtitles.")
        else
            m.status.text="Opening book…"
            SendRequest("textBook",url,invalid,{})
        end if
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

function MediaRequestArgs(operation as string, url as string, body as dynamic, headers as object) as dynamic
    originalUrl = url
    certificatePath = ""
    mapped = RokuPrivateMapURL(m.privateProfile, originalUrl)
    if mapped.matched
        if mapped.blocked
            if operation <> "videoReport" then m.status.text = "This saved server is locked until its private connection is repaired or forgotten."
            return invalid
        end if
        certificatePath = RokuPrivateCertificatePath(m.privateProfile)
        if certificatePath = ""
            if operation <> "videoReport" then m.status.text = "The private gateway certificate is unavailable. Pair the connection again."
            return invalid
        end if
        headers = RokuPrivateHeaders(headers, m.privateProfile, originalUrl)
        url = mapped.url
    end if
    return {operation:operation, url:url, body:body, headers:headers, certificatePath:certificatePath}
end function

sub SendRequest(operation as string, url as string, body as dynamic, headers as object)
    if m.request <> invalid then return
    args = MediaRequestArgs(operation, url, body, headers)
    if args = invalid then return
    if operation = "musicStar"
        args.rawBody = body
        args.body = invalid
    end if
    m.request = CreateObject("roSGNode", "ApiTask")
    m.request.ObserveField("result", "OnResponse")
    m.request.request = args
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
    endpoint = "/Items?userId=" + m.mediaUserId + "&Recursive=true&IncludeItemTypes=Movie,Episode,Video&Fields=MediaSources,MediaStreams&SortBy=DateCreated&SortOrder=Descending&Limit=6&StartIndex=" + offset
    SendRequest("library", m.server + endpoint, invalid, MediaHeaders(m.mediaToken))
end sub

sub OnResponse(event as object)
    result = event.GetData()
    m.request.UnobserveField("result")
    m.request = invalid
    data = result.data
    operation = result.operation
    if operation="textBook"
        BookOpen(data)
        return
    end if
    if Left(operation, 3) = "dvr"
        DvrResponse(result)
        return
    end if
    if result.status <> 200 and result.status <> 204
        if operation = "plexLogin" then m.pendingToken = ""
        if operation = "openSubsonicLogin"
            m.pendingToken = ""
            m.pendingServer = ""
            ShowHome("OpenSubsonic sign-in failed. Check the HTTPS server and API key.")
        else if operation = "music"
            m.status.text = "Music could not be loaded. Check the server and try again."
        else if operation = "musicStar"
            pendingStar = m.musicStarPending
            m.musicStarPending = invalid
            ShowOpenSubsonicStarFailure(pendingStar)
        else if operation = "podcast" or operation = "playlist"
            m.status.text = "The feed or playlist could not be reached."
        else if operation = "capabilities"
            ShowHome("Media playback is available. Pleazyng account service is temporarily unavailable.")
        else
            m.status.text = "The request could not be completed. You can retry without making another purchase."
        end if
        return
    end if
    if operation = "playlist"
        if data = invalid or data.Count() = 0
            m.status.text = "No supported HTTPS streams. Use an M3U with full links to MP4, HLS, MP3, M4A or M4B."
        else
            m.channels = data
            ShowMenu("Playlist", "", data, "channels")
        end if
    else if operation = "podcast"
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
    else if operation = "openSubsonicLogin"
        envelope = invalid
        if GetInterface(data, "ifAssociativeArray") <> invalid then envelope = data.Lookup("subsonic-response")
        if GetInterface(envelope, "ifAssociativeArray") = invalid or envelope.status <> "ok" or m.pendingToken = ""
            m.pendingToken = ""
            m.pendingServer = ""
            ShowHome("OpenSubsonic sign-in failed. Check the HTTPS server and API key.")
            return
        end if
        m.server = m.pendingServer
        m.pendingServer = ""
        m.mediaSource = "opensubsonic"
        m.mediaUserId = ""
        m.videoCheckpoints = {}
        m.mediaToken = m.pendingToken
        m.pendingToken = ""
        m.musicQuery = ""
        m.musicMode = "home"
        m.musicTarget = ""
        m.musicTargetStarred = false
        m.musicArtistName = ""
        m.musicAlbumArtist = ""
        m.musicRows = OpenSubsonicHomeRows()
        m.musicIndex = 0
        ShowMusic("Connected to OpenSubsonic. Choose search or browse.")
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
        m.videoCheckpoints = {}
        m.mediaToken = data.AccessToken
        LoadLibrary(0)
    else if operation = "music"
        if m.mediaSource = "opensubsonic"
            envelope = invalid
            if GetInterface(data, "ifAssociativeArray") <> invalid then envelope = data.Lookup("subsonic-response")
            if GetInterface(envelope, "ifAssociativeArray") <> invalid
                if m.musicMode = "album"
                    m.musicTargetStarred = OpenSubsonicIsStarred(envelope.album)
                else if m.musicMode = "artist"
                    m.musicTargetStarred = OpenSubsonicIsStarred(envelope.artist)
                end if
            end if
        end if
        m.musicRows = MusicRows(data, m.mediaSource = "plex", m.musicPage, m.mediaSource = "opensubsonic")
        m.musicIndex = 0
        label = "Select a track to start listening."
        if m.musicMode = "artists" or m.musicMode = "starredArtists"
            label = "Select an artist to browse albums."
        else if m.musicMode = "playlists"
            label = "Select a playlist to browse tracks."
        else if m.musicMode = "albums" or m.musicMode = "recent" or m.musicMode = "frequent" or m.musicMode = "starredAlbums" or m.musicMode = "artist"
            label = "Select an album to browse tracks."
        end if
        if m.musicRows[0].action = "musicPage" and m.musicPage > 0 then m.musicIndex = 1
        selectable = 0
        for each row in m.musicRows
            if row.action = "musicTrack" or row.action = "musicArtist" or row.action = "musicAlbum" or row.action = "musicPlaylist" then selectable = selectable + 1
        end for
        if selectable = 0
            if m.musicMode = "artists" or m.musicMode = "starredArtists"
                label = "No artists found. Choose another music view."
            else if m.musicMode = "playlists"
                label = "No playlists found. Choose another music view."
            else if m.musicMode = "albums" or m.musicMode = "recent" or m.musicMode = "frequent" or m.musicMode = "starredAlbums" or m.musicMode = "artist"
                label = "No albums found. Choose another music view."
            else
                label = "No playable tracks on this page."
            end if
        end if
        ShowMusic(label)
    else if operation = "musicStar"
        envelope = invalid
        if GetInterface(data, "ifAssociativeArray") <> invalid then envelope = data.Lookup("subsonic-response")
        pendingStar = m.musicStarPending
        m.musicStarPending = invalid
        if pendingStar = invalid then return
        if pendingStar.server <> m.server or pendingStar.token <> m.mediaToken or m.mediaSource <> "opensubsonic" then return
        if result.status <> 204 and (GetInterface(envelope, "ifAssociativeArray") = invalid or envelope.status <> "ok")
            ShowOpenSubsonicStarFailure(pendingStar)
            return
        end if
        starred = not pendingStar.wasStarred
        if pendingStar.kind = "track"
            if pendingStar.entry <> invalid then pendingStar.entry.openSubsonicStarred = starred
            for each row in m.musicRows
                if row.openSubsonicId = pendingStar.id then row.openSubsonicStarred = starred
            end for
            if m.audioCurrent <> invalid
                if m.audioCurrent.openSubsonicId = pendingStar.id
                    m.audioCurrent.openSubsonicStarred = starred
                    label = "Removed from OpenSubsonic favorites."
                    if starred then label = "Added to OpenSubsonic favorites."
                    ShowAudioMenu(label)
                end if
            end if
        else if (pendingStar.kind = "album" or pendingStar.kind = "artist") and m.musicMode = pendingStar.kind and m.musicTarget = pendingStar.id
            m.musicTargetStarred = starred
            for each row in m.musicRows
                if row.action = "musicStarTarget"
                    row.title = "Star this " + pendingStar.kind
                    if starred then row.title = "Unstar this " + pendingStar.kind
                end if
            end for
            label = "Removed from OpenSubsonic favorites."
            if starred then label = "Added to OpenSubsonic favorites."
            ShowMusic(label)
        end if
    else if operation = "plexLogin" or operation = "plexSections"
        if data = invalid or data.MediaContainer = invalid
            m.pendingToken = ""
            ShowHome("Plex did not return a usable library.")
            return
        end if
        if operation = "plexLogin"
            m.server = m.pendingServer
            m.videoCheckpoints = {}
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
                else if section.type = "artist" and RokuID(section.key, 12) and section.title <> invalid
                    entries.Push({title:section.title, action:"musicPage", page:0, id:section.key})
                end if
            end for
        end if
        label = "Choose a movie or music library. Music supports MP3, M4A and FLAC."
        if entries.Count() = 0 then label = "No Plex movie or music libraries were returned."
        entries.Push({title:"Back to Pleazyng", action:"home"})
        ShowMenu("Plex libraries", label, entries, "library")
    else if operation = "plexLibrary"
        if data = invalid or data.MediaContainer = invalid then return
        entries = []
        videos = data.MediaContainer.Metadata
        if videos <> invalid
            for each video in videos
                choice = PlexVideoChoice(video)
                if choice <> invalid and video.title <> invalid
                    completed = MediaCompleted(video, video.duration, true)
                    seconds = 0
                    if not completed then seconds = VideoResumeSeconds(video.viewOffset, video.duration, 1000)
                    row = {title:video.title, resumeSeconds:seconds, action:"plexPlay", part:choice.path, format:choice.format, backup:choice.backup, mediaKey:video.Media[0].Part[0].key, completed:completed}
                    row.ratingKey = video.ratingKey
                    SetVideoDuration(row, video.duration, video.Media[0].duration, 1000)
                    ApplyVideoCheckpoint(row, m.videoCheckpoints)
                    entries.Push(row)
                end if
            end for
        end if
        if m.mediaPage > 0 then entries.Push({title:"Previous page", action:"previous"})
        if videos <> invalid and videos.Count() = 6 then entries.Push({title:"Next page", action:"next"})
        entries.Push({title:"Back to Plex libraries", action:"library"})
        ShowMenu("Plex movies", "Plex can convert movies that this Roku cannot play directly.", entries, "library")
    else if operation = "library"
        if data = invalid or data.Items = invalid then return
        entries = []
        for each item in data.Items
            if RokuID(item.Id, 64) and item.Name <> invalid
                completed = MediaCompleted(item.UserData, item.RunTimeTicks, false)
                row = {title:item.Name, id:item.Id, action:"play", mediaKey:item.Id, completed:completed, copies:[], resumeSeconds:0}
                if not completed and item.UserData <> invalid and (item.PartCount = invalid or item.PartCount = 1)
                    row.resumeSeconds = VideoResumeSeconds(item.UserData.PlaybackPositionTicks, item.RunTimeTicks, 10000000)
                end if
                duration = item.RunTimeTicks
                if item.MediaSources <> invalid and item.MediaSources.Count() > 0 and item.MediaSources[0] <> invalid
                    first = item.MediaSources[0]
                    if first.SupportsTranscoding <> invalid then row.canTranscode = (VideoFlag(first.SupportsTranscoding) = true)
                    if VideoSourceID(first.Id)
                        row.sourceId = first.Id
                    else if first.Id <> invalid and first.Id <> ""
                        row.canTranscode = false
                    end if
                    duration = first.RunTimeTicks
                    if duration = invalid then duration = item.RunTimeTicks
                    for each source in item.MediaSources
                        if DirectVideoCopy(first, source, duration, item.PartCount)
                            if (source.Container = "mp4" or source.Container = "mkv") and source.MediaStreams <> invalid
                                track = PlaybackVideo(source.MediaStreams, false)
                                if track <> invalid
                                    rank = VideoRank(track, track.Codec)
                                    path = "/Videos/" + item.Id + "/stream." + source.Container + "?Static=true&MediaSourceId=" + source.Id.EncodeUriComponent()
                                    if rank > 0 and track.Codec <> invalid then row.copies.Push({path:path, sourceId:source.Id, format:source.Container, rank:rank, bitrate:Val(source.Bitrate.ToStr()), duration:duration})
                                end if
                            end if
                        end if
                    end for
                end if
                SetVideoDuration(row, item.RunTimeTicks, duration, 10000000)
                row.multipart = (item.PartCount <> invalid and item.PartCount <> 1)
                ApplyVideoCheckpoint(row, m.videoCheckpoints)
                entries.Push(row)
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

function PlaybackVideoCodec(value as dynamic) as string
    if value = invalid then return ""
    name = LCase(value.ToStr().Trim())
    if name = "hevc" or name = "h265" or name = "hvc1" or name = "hev1" then return "hevc"
    if name = "h264" or name = "avc" or name = "avc1" then return "h264"
    return ""
end function

function VideoRank(track as dynamic, codec as dynamic) as integer
    codec = PlaybackVideoCodec(codec)
    if codec = "" then return 0
    device = CreateObject("roDeviceInfo")
    if codec = "hevc" and not device.CanDecodeVideo({codec:"hevc"}).result then return 0
    return VideoSignalRank(track, codec, device.GetDisplayProperties())
end function

' Servers send layer flags as JSON booleans, numbers or strings.
function VideoFlag(value as dynamic) as dynamic
    if value = invalid then return invalid
    v = LCase(value.ToStr().Trim())
    if v = "true" or v = "1" then return true
    if v = "false" or v = "0" then return false
    return invalid
end function

function PlaybackVideo(streams as dynamic, plex as boolean) as dynamic
    if streams = invalid then return invalid
    best = invalid
    rank = 0
    for each candidate in streams
        priority = 0
        if candidate <> invalid
            if plex
                if candidate.streamType = 1 or candidate.streamType = "1"
                    priority = 1
                    if VideoFlag(candidate.default) = true then priority = 2
                    if VideoFlag(candidate.selected) = true then priority = 3
                end if
            else if candidate.Type = "Video" and VideoFlag(candidate.IsExternal) <> true
                priority = 1
                if VideoFlag(candidate.IsDefault) = true then priority = 2
            end if
        end if
        if priority > rank
            best = candidate
            rank = priority
        end if
    end for
    return best
end function

function VideoDolbyTag(tag as dynamic) as boolean
    if tag = invalid then return false
    value = LCase(tag.ToStr().Trim())
    if value = "dovi" or value = "dolbyvision" or value = "dolby vision" or value = "dolby-vision" or value = "dolby_vision" then return true
    if Len(value) > 4 and Mid(value, 5, 1) <> "." and Mid(value, 5, 1) <> "/" then return false
    prefix = Left(value, 4)
    return prefix = "dvhe" or prefix = "dvh1" or prefix = "dvav" or prefix = "dva1" or prefix = "dav1"
end function

function VideoRangeLabel(value as dynamic) as string
    if value = invalid then return ""
    label = UCase(value.ToStr().Trim())
    if label = "HDR 10" then return "HDR10"
    if label = "HDR10+" or label = "HDR 10+" then return "HDR10PLUS"
    return label
end function

' 1, 2 and 4 are the PQ, SDR and HLG compatibility IDs. Zero means
' unspecified. A negative value identifies contradictory metadata.
function VideoBaseSignal(kind as dynamic, transfer as dynamic) as integer
    rangeId = 0
    if kind = "HDR10" or kind = "HDR10PLUS" or kind = "DOVIWITHHDR10" or kind = "DOVIWITHHDR10PLUS" or kind = "DOVIWITHELHDR10PLUS" then rangeId = 1
    if kind = "SDR" or kind = "DOVIWITHSDR" then rangeId = 2
    if kind = "HLG" or kind = "DOVIWITHHLG" then rangeId = 4
    transferId = 0
    if transfer = "smpte2084" or transfer = "st2084" or transfer = "smpte-st-2084" or transfer = "pq" then transferId = 1
    if transfer = "bt709" or transfer = "bt.709" or transfer = "smpte170m" then transferId = 2
    if transfer = "arib-std-b67" or transfer = "hlg" then transferId = 4
    if rangeId = 0 then return transferId
    if transferId <> 0 and rangeId <> transferId then return -1
    return rangeId
end function

' The caller has verified that the codec can be decoded. Rank only the
' signal and the compatible base. Unknown capability flags do not grant HDR.
function VideoSignalRank(track as dynamic, codec as string, display as dynamic) as integer
    if display = invalid then display = {}
    if track = invalid
        if codec = "hevc" then return 2
        return 1
    end if
    profile = track.DOVIProfile
    if profile = invalid then profile = track.DvProfile
    compat = track.DOVIBlCompatID
    if compat = invalid then compat = track.DvBlSignalCompatibilityId
    if profile <> invalid then profile = Val(profile.ToStr())
    if compat <> invalid then compat = Val(compat.ToStr())
    kind = VideoRangeLabel(track.VideoRangeType)
    secondary = VideoRangeLabel(track.VideoRange)
    if kind = "DOVIINVALID" or secondary = "DOVIINVALID" then return 0
    primaryId = VideoBaseSignal(kind, invalid)
    secondaryId = VideoBaseSignal(secondary, invalid)
    if primaryId > 0 and secondaryId > 0 and primaryId <> secondaryId then return 0
    if (kind = "HDR" and secondaryId = 2) or (secondary = "HDR" and primaryId = 2) then return 0
    markedEL = kind = "DOVIWITHEL" or kind = "DOVIWITHELHDR10PLUS" or secondary = "DOVIWITHEL" or secondary = "DOVIWITHELHDR10PLUS"
    markedDolby = Left(kind, 4) = "DOVI" or Left(secondary, 4) = "DOVI" or VideoDolbyTag(kind) or VideoDolbyTag(secondary)
    if secondaryId > 0 and (primaryId = 0 or Left(secondary, 4) = "DOVI") then kind = secondary
    transfer = track.colorTrc
    if transfer = invalid then transfer = track.ColorTransfer
    if transfer <> invalid then transfer = LCase(transfer.ToStr().Trim())
    signal = VideoBaseSignal(kind, transfer)
    if signal < 0 then return 0
    el = VideoFlag(track.DOVIELPresent) = true or VideoFlag(track.DvElPresentFlag) = true or VideoFlag(track.ElPresentFlag) = true
    if markedEL then el = true
    rpu = VideoFlag(track.DOVIRPUPresent) = true or VideoFlag(track.DvRpuPresentFlag) = true or VideoFlag(track.RpuPresentFlag) = true
    dolby = profile <> invalid or compat <> invalid or VideoFlag(track.DOVIPresent) = true or el or rpu
    if track.DvVersionMajor <> invalid and Val(track.DvVersionMajor.ToStr()) > 0 then dolby = true
    if track.VideoDoViTitle <> invalid and track.VideoDoViTitle <> "" then dolby = true
    if VideoDolbyTag(track.codecID) or VideoDolbyTag(track.CodecTag) or VideoDolbyTag(track.CodecTagString) then dolby = true
    if dolby or markedDolby
        if codec <> "hevc" or VideoFlag(track.DOVIBLPresent) = false or VideoFlag(track.DvBlPresentFlag) = false or VideoFlag(track.BlPresentFlag) = false then return 0
        if profile = 7
            if compat <> invalid and compat <> 6 then return 0
            if signal = 0 and compat = invalid then return 0
            if signal <> 0 and signal <> 1 then return 0
            if display.HDR10 = true then return 3
            return 0
        end if
        if el then return 0
        if profile = 8 and compat <> invalid and compat <> 1 and compat <> 2 and compat <> 4 then return 0
        if profile <> 5 and compat <> invalid and signal <> 0 and compat <> signal then return 0
        noRpu = VideoFlag(track.DOVIRPUPresent) = false or VideoFlag(track.DvRpuPresentFlag) = false or VideoFlag(track.RpuPresentFlag) = false
        if display.DolbyVision = true and (profile = 5 or profile = 8) and not noRpu then return 7
        if profile <> invalid and profile <> 8 then return 0
        ' Transfer alone cannot prove that an unidentified Dolby stream has a usable base.
        if compat = invalid
            if kind = "DOVIWITHSDR" then compat = 2
            if kind = "DOVIWITHHLG" then compat = 4
            if kind = "DOVIWITHHDR10" or kind = "DOVIWITHHDR10PLUS" then compat = 1
        end if
        if compat = 2 then return 3
        if compat = 4 and display.HLG = true then return 3
        if compat = 1 and display.HDR10 = true then return 3
        return 0
    end if
    if (kind = "HDR" or secondary = "HDR") and (signal = 0 or signal = 2) then return 0
    if signal = 4
        if display.HLG = true then return 4
        return 0
    end if
    if kind = "HDR10PLUS" and display.Hdr10Plus = true then return 6
    if signal = 1
        if display.HDR10 = true then return 5
        return 0
    end if
    if codec = "hevc" then return 2
    return 1
end function

function LibraryVideoChoice(entry as object, bitrate as string) as dynamic
    backup = invalid
    if entry.canTranscode <> false
        resource = "/Videos/" + entry.id
        encode = resource + "/master.m3u8?VideoCodec=h264&AudioCodec=aac&AllowVideoStreamCopy=false&AllowAudioStreamCopy=false&VideoBitrate=" + bitrate
        if entry.sourceId <> invalid then encode = encode + "&MediaSourceId=" + entry.sourceId.EncodeUriComponent()
        backup = {path:encode, format:"hls", sourceId:entry.sourceId}
    end if
    return VideoAlternates(entry.copies, Val(bitrate), 10000000, backup)
end function

function VideoSourceID(value as dynamic) as boolean
    if GetInterface(value, "ifString") = invalid then return false
    return CreateObject("roRegex", "^[!-~]{1,128}$", "").IsMatch(value)
end function

function DirectVideoCopy(first as dynamic, source as dynamic, duration as dynamic, parts as dynamic) as boolean
    if source = invalid or first = invalid then return false
    if not VideoSourceID(source.Id) or source.Bitrate = invalid then return false
    if source.SupportsDirectPlay <> invalid and VideoFlag(source.SupportsDirectPlay) <> true then return false
    if source.Id = first.Id then return true
    if not RokuID(source.Id, 128) then return false
    if parts <> invalid
        if parts > 1 then return false
    end if
    return SameVideoLength(duration, source.RunTimeTicks, 10000000)
end function

' Match the TV clients' tighter relative bound for short clips.
function SameVideoLength(original as dynamic, candidate as dynamic, second as integer) as boolean
    if not VideoTimeValid(original) or not VideoTimeValid(candidate) then return false
    if original <= 0 or candidate <= 0 then return false
    delta = Abs(original - candidate)
    return delta <= second and delta <= original / 50 and delta <= candidate / 50
end function

' Rebuild a bounded chain on each play. Never mutate the library choices
' or attach a different edition, a stacked part or a repeated URL.
function VideoAlternates(copies as object, ceiling as integer, tolerance as integer, lastChoice as dynamic) as dynamic
    if copies.Count() = 0 then return lastChoice
    duration = copies[0].duration
    used = {}
    first = invalid
    tail = invalid
    ' Take higher ranks first so duplicate server rows cannot demote a URL.
    for level = 7 to 1 step -1
        for each candidate in copies
            allowed = (ceiling = 0) or (candidate.bitrate > 0 and candidate.bitrate <= ceiling)
            if allowed and candidate.rank = level and not used.DoesExist(candidate.path)
                sameCut = (candidate.path = copies[0].path)
                if SameVideoLength(duration, candidate.duration, tolerance) then sameCut = true
                if sameCut
                    choice = {path:candidate.path, format:candidate.format, sourceId:candidate.sourceId, backup:lastChoice}
                    if first = invalid
                        first = choice
                    else
                        tail.backup = choice
                    end if
                    tail = choice
                    used[candidate.path] = true
                    exit for
                end if
            end if
        end for
    end for
    if first = invalid then return lastChoice
    return first
end function

function PlexVideoChoice(video as object) as dynamic
    if video.Media = invalid or video.Media.Count() = 0 then return invalid
    original = video.Media[0]
    if original.Part = invalid or original.Part.Count() <> 1 then return invalid
    key = original.Part[0].key
    if key = invalid or Instr(1, key, "..") > 0 or not CreateObject("roRegex", "^/library/parts/[0-9]+/[0-9]+/[A-Za-z0-9_.-]+$", "i").IsMatch(key) then return invalid
    duration = original.duration
    if duration = invalid then duration = video.duration
    ' Anchor to the requested edition even if its signal cannot be decoded.
    copies = [{path:key, duration:duration, rank:0, bitrate:0}]
    encode = invalid
    if RokuID(video.ratingKey, 19) and CreateObject("roRegex", "^[1-9][0-9]{0,18}$", "").IsMatch(video.ratingKey)
        path = "/video/:/transcode/universal/start.m3u8?hasMDE=1&path=%2Flibrary%2Fmetadata%2F" + video.ratingKey.ToStr()
        path = path + "&mediaIndex=0&partIndex=0&protocol=hls&directPlay=0&directStream=0&directStreamAudio=0"
        path = path + "&fastSeek=1&autoAdjustQuality=0&maxVideoBitrate=12000&maxAudioChannels=2"
        path = path + "&X-Plex-Client-Profile-Name=Generic&X-Plex-Client-Profile-Extra=add-transcode-target%28type%3DvideoProfile%26context%3Dstreaming%26protocol%3Dhls%26container%3Dmpegts%26videoCodec%3Dh264%26audioCodec%3Daac%29"
        encode = {path:path, format:"hls"}
    end if
    for each media in video.Media
        if (media.container = "mp4" or media.container = "mkv") and media.Part <> invalid and media.Part.Count() = 1
            part = media.Part[0]
            if part.key <> invalid and CreateObject("roRegex", "^/library/parts/[A-Za-z0-9_./-]+[.]" + media.container + "$", "i").IsMatch(part.key) and Instr(1, part.key, "..") = 0
                stream = PlaybackVideo(part.Stream, true)
                codec = media.videoCodec
                if stream <> invalid and stream.codec <> invalid
                    if stream.codec.ToStr().Trim() <> "" then codec = stream.codec
                end if
                rank = VideoRank(stream, codec)
                if rank > 0 then copies.Push({path:part.key, format:media.container, duration:media.duration, rank:rank, bitrate:0})
            end if
        end if
    end for
    return VideoAlternates(copies, 0, 1000, encode)
end function

function RokuID(value as dynamic, maxLength as integer) as boolean
    if value = invalid or GetInterface(value, "ifString") = invalid then return false
    if Len(value) = 0 or Len(value) > maxLength then return false
    return CreateObject("roRegex", "^[A-Za-z0-9_-]+$", "").IsMatch(value)
end function

' The reporting task never owns the foreground navigation request. Bind the
' route, certificate and authentication while this connection is still active.
sub StartNextVideoReport()
    if m.videoReportTask <> invalid or m.videoReports.Count() = 0 then return
    m.videoReportTask = CreateObject("roSGNode", "ApiTask")
    m.videoReportTask.ObserveField("result", "OnVideoReportDone")
    m.videoReportTask.request = m.videoReports.Shift()
    m.videoReportTask.control = "RUN"
end sub

' Scrobbles own their request task so a completion report cannot block track
' advancement, foreground navigation, or ordinary server requests.
sub StartNextMusicScrobble()
    if m.musicScrobbleTask <> invalid or m.musicScrobbles.Count() = 0 then return
    m.musicScrobbleTask = CreateObject("roSGNode", "ApiTask")
    m.musicScrobbleTask.ObserveField("result", "OnMusicScrobbleDone")
    m.musicScrobbleTask.request = m.musicScrobbles.Shift()
    m.musicScrobbleTask.control = "RUN"
end sub

sub OnMusicScrobbleDone()
    m.musicScrobbleTask = invalid
    StartNextMusicScrobble()
end sub

sub QueueOpenSubsonicScrobble(entry as dynamic)
    if entry = invalid or m.audioReturn <> "music" or m.mediaSource <> "opensubsonic" then return
    body = OpenSubsonicScrobbleBody(m.mediaToken, entry.openSubsonicId, entry.openSubsonicStartedAt)
    if body = invalid then return
    args = MediaRequestArgs("musicScrobble", m.server + "/rest/scrobble.view", invalid, {"Accept":"application/json"})
    if args = invalid then return
    args.rawBody = body
    if m.musicScrobbles.Count() >= 32 then m.musicScrobbles.Shift()
    m.musicScrobbles.Push(args)
    StartNextMusicScrobble()
end sub

sub OnVideoReportDone()
    m.videoReportTask = invalid
    StartNextVideoReport()
end sub

function VideoReportPlan(entry as object, plex as boolean, session as string, source as dynamic, converted as boolean) as dynamic
    if entry.multipart = true then return invalid
    id = entry.id
    if plex then id = entry.ratingKey
    if not RokuID(id, 64) then return invalid
    method = "DirectPlay"
    if converted then method = "Transcode"
    return {id:id, plex:plex, session:session, source:source, method:method, started:false, stopped:false, paused:false, lastMs:0, positionMs:0, durationMs:0}
end function

function VideoReport(plan as dynamic, state as string, seconds as float, duration as float) as dynamic
    if plan = invalid then return invalid
    if plan.stopped then return invalid
    ending = state = "finished" or state = "stopped"
    if not ending and state <> "playing" and state <> "paused" then return invalid
    if not plan.started and state <> "playing" then return invalid
    if duration > 0 and duration <= 31536000 then plan.durationMs = Int(duration * 1000.0# + 0.5)
    if plan.durationMs <= 0 then return invalid
    if state = "finished"
        plan.positionMs = plan.durationMs
    else if seconds >= 0 and seconds * 1000 <= plan.durationMs and (not ending or seconds > 0)
        plan.positionMs = Int(seconds * 1000.0# + 0.5)
    end if
    paused = state = "paused"
    progress = plan.started and not ending
    if progress and plan.paused = paused and Abs(plan.positionMs - plan.lastMs) < 10000 then return invalid
    plan.lastMs = plan.positionMs
    plan.paused = paused
    plan.started = true
    plan.stopped = ending
    if plan.plex
        if ending then state = "stopped"
        path = "/:/timeline?ratingKey=" + plan.id + "&key=%2Flibrary%2Fmetadata%2F" + plan.id + "&state=" + state
        path = path + "&time=" + plan.positionMs.ToStr() + "&duration=" + plan.durationMs.ToStr()
        return {path:path, body:invalid, progress:progress}
    end if
    path = "/Sessions/Playing"
    if progress then path = path + "/Progress"
    if ending then path = path + "/Stopped"
    payload = {ItemId:plan.id, PlaySessionId:plan.session, PlayMethod:plan.method, PositionTicks:plan.positionMs * 10000&, IsPaused:paused, CanSeek:true}
    if plan.source <> invalid then payload.MediaSourceId = plan.source
    return {path:path, body:payload, progress:progress}
end function

sub OnVideoPosition()
    PostVideoState(m.player.state)
end sub

sub PostVideoState(state as string)
    update = VideoReport(m.videoPlan, state, m.player.position, m.player.duration)
    QueueVideoRequest(update)
end sub

' Cleanup is separate from progress. A manifest may fail before the first
' frame, when there is no duration or timeline report to send.
function VideoEncoderRelease(provider as string, path as string, session as string) as dynamic
    if not RokuID(session, 64) then return invalid
    if provider = "plex" and Instr(1, path, "/video/:/transcode/universal/start.m3u8?") = 1
        return {path:"/video/:/transcode/universal/stop?session=" + session, progress:false, remove:false}
    end if
    if (provider = "jellyfin" or provider = "emby") and CreateObject("roRegex", "^/Videos/[A-Za-z0-9_-]+/master[.]m3u8[?]", "").IsMatch(path)
        return {path:"/Videos/ActiveEncodings?deviceId=PleazyngRoku&playSessionId=" + session, progress:false, remove:true}
    end if
    return invalid
end function

sub QueueVideoRequest(update as dynamic)
    if update = invalid or m.mediaToken = "" then return
    args = MediaRequestArgs("videoReport", m.server + update.path, update.body, MediaHeaders(m.mediaToken))
    if args = invalid then return
    args.progress = update.progress
    args.remove = update.remove = true
    count = m.videoReports.Count()
    if count > 0 and update.progress
        if m.videoReports[count-1].progress then m.videoReports.Pop()
    end if
    if m.videoReports.Count() >= 32 then return
    m.videoReports.Push(args)
    StartNextVideoReport()
end sub

sub PlayVideo(url as string, format as string, token as string, rowIndex = -1 as integer, backup = invalid as dynamic, resume = 0 as float, sourceId = invalid as dynamic)
    m.videoBackup = invalid
    m.videoPlan = invalid
    m.videoRelease = invalid
    session = ""
    if rowIndex >= 0 and rowIndex < m.entries.Count() and m.screen = "library"
        session = CreateObject("roDeviceInfo").GetRandomUUID()
        if m.mediaSource = "plex" and format = "hls" and Instr(1, url, m.server + "/video/:/transcode/universal/start.m3u8?") = 1
            url = url + "&session=" + session
        else if (m.mediaSource = "jellyfin" or m.mediaSource = "emby") and Instr(1, url, m.server + "/Videos/") = 1
            url = url + "&DeviceId=PleazyngRoku&PlaySessionId=" + session
        end if
    end if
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
    if m.nextCaption<>"" and Left(LCase(originalUrl),8)="https://"
        tracks=CaptionList(m.nextCaption,token,mapped.matched,rowIndex)
        if tracks<>invalid
            item.SubtitleTracks=tracks
            m.nextCaption=""
            if m.screen="home" then ShowHome("Press * to choose External subtitles.")
        end if
    end if
    if resume > 0 then item.playStart = Int(resume)
    m.videoBackup = backup
    m.videoResume = resume
    headers = {}
    if token <> "" then headers = MediaHeaders(token)
    if mapped.matched
        headers = RokuPrivateHeaders(headers, m.privateProfile, originalUrl)
        item.HttpCertificatesFile = certificatePath
        item.HttpHeaders = RokuPrivateHeaderArray(headers)
    else
        item.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
        item.HttpHeaders = RokuPrivateHeaderArray(headers)
    end if
    if session <> ""
        if format = "hls" and Instr(1, originalUrl, m.server + "/") = 1
            m.videoRelease = VideoEncoderRelease(m.mediaSource, Mid(originalUrl, Len(m.server) + 1), session)
        end if
        m.videoPlan = VideoReportPlan(m.entries[rowIndex], m.mediaSource = "plex", session, sourceId, m.videoRelease <> invalid)
    end if
    m.videoRow = rowIndex
    ResetResumeAudio()
    m.player.content = item
    m.player.visible = true
    m.player.SetFocus(true)
    m.player.control = "play"
    RoomBegin(rowIndex, format)
end sub

sub StopVideo()
    PostVideoState("stopped")
    QueueVideoRequest(m.videoRelease)
    m.videoRelease = invalid
    m.videoPlan = invalid
    RoomEnd()
    ResetResumeAudio()
    m.videoBackup = invalid
    m.videoRow = -1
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

sub ResetResumeAudio()
    m.pausedAudioPosition = invalid
    m.waitingForResumeAudio = false
end sub

sub OnResumeAudioTrack(event as object)
    if not m.waitingForResumeAudio or event.GetData() = "" then return
    anchor = m.pausedAudioPosition
    ResetResumeAudio()
    if anchor = invalid or m.player.state <> "playing" or m.player.mute then return
    ' Roku OS owns track selection. Recover only the short VOD interval
    ' actually lost to an empty track, leaving trick play and live TV alone.
    delta = m.player.position - anchor
    if delta >= 0.25 and delta <= 5 and m.player.duration > anchor then m.player.seek = anchor
end sub

sub OnPlayerState(event as object)
    PostVideoState(event.GetData())
    if event.GetData() = "paused"
        if m.roomTask <> invalid
            if m.roomSummary <> "" then RoomNotice(m.roomSummary)
        end if
        ResetResumeAudio()
        if m.videoRow >= 0 and m.player.currentAudioTrack <> "" and not m.player.mute and m.player.duration > 0
            m.pausedAudioPosition = m.player.position
        end if
    else if event.GetData() = "playing" and m.pausedAudioPosition <> invalid
        if m.player.currentAudioTrack = "" and abs(m.player.position - m.pausedAudioPosition) < 0.25
            m.waitingForResumeAudio = true
        else
            ResetResumeAudio()
        end if
    end if
    if event.GetData() = "error" and m.videoBackup <> invalid and m.screen = "library" and m.videoRow >= 0
        nextVideo = m.videoBackup
        resumeAt = m.player.position
        if resumeAt <= 0 then resumeAt = m.videoResume
        row = m.videoRow
        StopVideo()
        PlayVideo(m.server + nextVideo.path, nextVideo.format, m.mediaToken, row, nextVideo.backup, resumeAt, nextVideo.sourceId)
        return
    end if
    if event.GetData() = "finished" and m.screen = "library" and m.videoRow >= 0 and m.videoRow < m.entries.Count()
        entry = m.entries[m.videoRow]
        if entry.mediaKey <> invalid
            entry.completed = true
            entry.resumeSeconds = 0
            m.videoCheckpoints[VideoCheckpointKey(entry)] = {seconds:0, duration:entry.lengthSeconds}
            row = m.menu.content.GetChild(m.videoRow)
            row.title = MenuTitle(entry)
            UpdateSpotlight(m.videoRow)
        end if
    end if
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
    if m.readingPages<>invalid then return BookKey(key,press)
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
        if m.screen = "library" and m.videoRow >= 0 and m.videoRow < m.entries.Count()
            entry = m.entries[m.videoRow]
            SaveVideoCheckpoint(entry, m.videoCheckpoints, m.player.position, m.player.duration)
            row = m.menu.content.GetChild(m.videoRow)
            row.title = MenuTitle(entry)
            UpdateSpotlight(m.videoRow)
        end if
        StopVideo()
        return true
    end if
    if m.screen = "gameDetail"
        ShowGames("")
        return true
    end if
    if m.screen = "cacheBusy"
        OfflineCancel()
        return true
    end if
    if m.screen = "savedDetail" or m.screen = "channels" or m.screen = "cache"
        ShowSavedMedia("")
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
    match = GameLinkMatch(invitation,mode)
    if match = invalid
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
    m.steamGame.invite = {origin:match[1], key:match[4], mode:mode, hd:m.gameHD}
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
    if entry.musicHeaders <> invalid
        node.httpHeaders = entry.musicHeaders
        node.httpCertificatesFile = entry.certificate
        m.audioResume = invalid
    end if
    m.audio.content = node
    ShowAudioMenu("Opening audio…")
    m.audio.control = "play"
end sub

sub ShowAudioMenu(message as string)
    if m.audioCurrent = invalid then return
    entries = [
        {title:"Play / pause", action:"audioToggle"},
        {title:"Back 15 seconds", action:"audioBack"},
        {title:"Forward 30 seconds", action:"audioForward"},
        {title:"Stop listening", action:"audioStop"}
    ]
    if m.audioReturn = "music"
        if m.mediaSource = "opensubsonic" and SafeOpenSubsonicValue(m.audioCurrent.openSubsonicId, 2048)
            starTitle = "Star current track"
            if m.audioCurrent.openSubsonicStarred then starTitle = "Unstar current track"
            entries.Push({title:starTitle, action:"musicStarCurrent"})
        end if
        if m.musicIndex > 0 and m.musicRows[m.musicIndex - 1].action = "musicTrack" then entries.Push({title:"Previous track", action:"musicSkip", index:m.musicIndex - 1})
        if m.musicIndex + 1 < m.musicRows.Count() and m.musicRows[m.musicIndex + 1].action = "musicTrack" then entries.Push({title:"Next track", action:"musicSkip", index:m.musicIndex + 1})
    end if
    ShowMenu(MenuTitle(m.audioCurrent), message, entries, "listening")
end sub

sub ToggleOpenSubsonicStar()
    if m.audioReturn <> "music" or m.mediaSource <> "opensubsonic" or m.audioCurrent = invalid then return
    if m.musicStarPending <> invalid then return
    QueueOpenSubsonicStar(m.audioCurrent.openSubsonicId, "track", m.audioCurrent.openSubsonicStarred, m.audioCurrent)
end sub

sub ToggleOpenSubsonicTargetStar()
    if m.mediaSource <> "opensubsonic" or (m.musicMode <> "album" and m.musicMode <> "artist") or m.musicStarPending <> invalid then return
    if not SafeOpenSubsonicValue(m.musicTarget, 2048) then return
    QueueOpenSubsonicStar(m.musicTarget, m.musicMode, m.musicTargetStarred, invalid)
end sub

sub QueueOpenSubsonicStar(id as dynamic, kind as string, wasStarred as boolean, entry as dynamic)
    if m.request <> invalid then return
    request = OpenSubsonicStarRequest(m.mediaToken, id, kind, not wasStarred)
    if request = invalid then return
    SendRequest("musicStar", m.server + request.path, request.body, {"Accept":"application/json"})
    if m.request <> invalid
        m.musicStarPending = {id:id, kind:kind, wasStarred:wasStarred, server:m.server, token:m.mediaToken, entry:entry}
    end if
end sub

sub ShowOpenSubsonicStarFailure(pending as dynamic)
    message = "Could not update the OpenSubsonic favorite. Try again."
    if pending = invalid
        m.status.text = message
        return
    end if
    if pending.kind = "track"
        if m.audioCurrent <> invalid
            if m.audioCurrent.openSubsonicId = pending.id
                ShowAudioMenu(message)
                return
            end if
        end if
    else if m.musicMode = pending.kind and m.musicTarget = pending.id
        ShowMusic(message)
        return
    end if
    m.status.text = message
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
    if m.audioReturn = "music"
        m.audioCurrent = invalid
        m.audioResume = invalid
        m.audio.control = "stop"
        m.audio.content = invalid
        ShowMusic(message)
        return
    end if
    if m.audio.state = "finished"
        m.audioCurrent.completed = true
        m.audioPositions.Delete(m.audioCurrent.url)
    else if m.audio.position <> invalid and m.audio.position > 0
        m.audioCurrent.completed = false
        m.audioPositions[m.audioCurrent.url] = m.audio.position
    end if
    m.audioCurrent = invalid
    m.audioResume = invalid
    m.audio.control = "stop"
    if m.audioReturn = "cache"
        OfflineStart({action:"list"})
    else if m.audioReturn = "channels"
        ShowMenu("Playlist", message, m.channels, "channels")
    else if m.audioReturn = "savedDetail"
        ShowSavedMedia(message)
    else if m.audioReturn = "episodes"
        ShowEpisodes(message)
    else
        ShowHome(message)
    end if
end sub

sub OnAudioState(event as object)
    if m.audioCurrent = invalid then return
    state = event.GetData()
    if state = "playing"
        if m.audioReturn = "music" and m.audioCurrent.openSubsonicId <> invalid and m.audioCurrent.openSubsonicStartedAt = invalid
            m.audioCurrent.openSubsonicStartedAt = CreateObject("roDateTime").AsSeconds().ToStr() + "000"
        end if
        if m.audioResume <> invalid
            m.audio.seek = m.audioResume
            m.audioResume = invalid
        end if
        m.status.text = "Playing"
    else if state = "paused"
        m.status.text = "Paused"
    else if state = "finished"
        QueueOpenSubsonicScrobble(m.audioCurrent)
        LeaveAudio("Finished listening.")
        if m.screen = "music" then StartMusic(m.musicIndex + 1)
    else if state = "error"
        LeaveAudio("Audio playback failed. Check the stream and try again.")
    end if
end sub
