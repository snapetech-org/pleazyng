' Only accept paths belonging to the signed-in server. Never forward
' credentials to URLs supplied by catalog metadata.
function SafeOpenSubsonicValue(value as dynamic, maxLength as integer) as boolean
    if value = invalid or GetInterface(value, "ifString") = invalid then return false
    if Len(value) < 1 or Len(value) > maxLength then return false
    for index = 1 to Len(value)
        code = Asc(Mid(value, index, 1))
        if code < 32 or code = 127 then return false
    end for
    return true
end function

function OpenSubsonicPath(server as string, apiKey as string, method as string, params as dynamic) as string
    path = server + "/rest/" + method + ".view?apiKey=" + apiKey.EncodeUriComponent() + "&v=1.16.1&c=Pleazyng-Roku&f=json"
    if params <> invalid
        for each name in params
            value = params[name]
            if GetInterface(value, "ifToStr") <> invalid then path = path + "&" + name + "=" + value.ToStr().EncodeUriComponent()
        end for
    end if
    return path
end function

' A completed play is submitted in an authenticated form POST. Keep the API
' key out of the request URL and reject unsafe identifiers before encoding.
function OpenSubsonicScrobbleBody(apiKey as dynamic, id as dynamic, timeMs as dynamic) as dynamic
    if not SafeOpenSubsonicValue(apiKey, 1800) or not SafeOpenSubsonicValue(id, 2048) then return invalid
    if GetInterface(timeMs, "ifString") = invalid or not CreateObject("roRegex", "^[0-9]{13}$", "").IsMatch(timeMs) then return invalid
    return "id=" + id.EncodeUriComponent() + "&time=" + timeMs + "&submission=true&apiKey=" + apiKey.EncodeUriComponent() + "&v=1.16.1&c=Pleazyng-Roku&f=json"
end function

function OpenSubsonicIsStarred(row as dynamic) as boolean
    if GetInterface(row, "ifAssociativeArray") = invalid then return false
    value = row.Lookup("starred")
    if GetInterface(value, "ifString") <> invalid then return value.Trim() <> ""
    return value = true
end function

' Keep OpenSubsonic favorite mutations on an authenticated form POST. The
' entity kind selects the protocol field; callers cannot supply a URL.
function OpenSubsonicStarRequest(apiKey as dynamic, id as dynamic, kind as dynamic, starred as boolean) as dynamic
    if not SafeOpenSubsonicValue(apiKey, 1800) or not SafeOpenSubsonicValue(id, 2048) then return invalid
    field = ""
    if kind = "track"
        field = "id"
    else if kind = "album"
        field = "albumId"
    else if kind = "artist"
        field = "artistId"
    else
        return invalid
    end if
    method = "unstar"
    if starred then method = "star"
    body = "apiKey=" + apiKey.EncodeUriComponent() + "&" + field + "=" + id.EncodeUriComponent() + "&v=1.16.1&c=Pleazyng-Roku&f=json"
    return {path:"/rest/" + method + ".view", body:body}
end function

function OpenSubsonicEnvelope(data as dynamic) as dynamic
    if GetInterface(data, "ifAssociativeArray") = invalid then return invalid
    envelope = data.Lookup("subsonic-response")
    if GetInterface(envelope, "ifAssociativeArray") = invalid or envelope.status <> "ok" then return invalid
    return envelope
end function

function OpenSubsonicRows(data as dynamic, mode as string) as object
    rows = []
    envelope = OpenSubsonicEnvelope(data)
    if envelope = invalid then return rows
    result = invalid
    if mode = "search"
        result = envelope.searchResult3
        if GetInterface(result, "ifAssociativeArray") <> invalid then rows = result.song
    else if mode = "artists"
        result = envelope.artists
        if GetInterface(result, "ifAssociativeArray") = invalid then return []
        groups = result.index
        if GetInterface(groups, "ifArray") <> invalid
            for each group in groups
                if GetInterface(group, "ifAssociativeArray") <> invalid
                    artists = group.artist
                    if GetInterface(artists, "ifArray") <> invalid
                        for each artist in artists
                            rows.Push(artist)
                        end for
                    else
                        if GetInterface(artists, "ifAssociativeArray") <> invalid then rows.Push(artists)
                    end if
                end if
            end for
        else
            if GetInterface(groups, "ifAssociativeArray") <> invalid
                artists = groups.artist
                if GetInterface(artists, "ifArray") <> invalid
                    rows = artists
                else
                    if GetInterface(artists, "ifAssociativeArray") <> invalid then rows.Push(artists)
                end if
            end if
        end if
    else if mode = "albums" or mode = "recent" or mode = "frequent"
        result = envelope.albumList2
        if GetInterface(result, "ifAssociativeArray") <> invalid then rows = result.album
    else if mode = "starredAlbums"
        result = envelope.starred2
        if GetInterface(result, "ifAssociativeArray") <> invalid then rows = result.album
    else if mode = "starredArtists"
        result = envelope.starred2
        if GetInterface(result, "ifAssociativeArray") <> invalid then rows = result.artist
    else if mode = "playlists"
        result = envelope.playlists
        if GetInterface(result, "ifAssociativeArray") <> invalid then rows = result.playlist
    else if mode = "playlist"
        result = envelope.playlist
        if GetInterface(result, "ifAssociativeArray") <> invalid and result.id = m.musicTarget then rows = result.entry
    else if mode = "starredTracks"
        result = envelope.starred2
        if GetInterface(result, "ifAssociativeArray") <> invalid then rows = result.song
    else if mode = "artist"
        result = envelope.artist
        if GetInterface(result, "ifAssociativeArray") <> invalid and result.id = m.musicTarget then rows = result.album
    else if mode = "album"
        result = envelope.album
        if GetInterface(result, "ifAssociativeArray") <> invalid and result.id = m.musicTarget then rows = result.song
    end if
    if GetInterface(rows, "ifArray") <> invalid then return rows
    if GetInterface(rows, "ifAssociativeArray") <> invalid then return [rows]
    rows = []
    return rows
end function

function OpenSubsonicEntry(row as dynamic, mode as string) as dynamic
    if GetInterface(row, "ifAssociativeArray") = invalid then return invalid
    if mode = "artists" or mode = "starredArtists"
        if not SafeOpenSubsonicValue(row.id, 2048) or GetInterface(row.name, "ifString") = invalid or row.name.Trim() = "" then return invalid
        return {title:row.name, action:"musicArtist", id:row.id}
    else if mode = "albums" or mode = "recent" or mode = "frequent" or mode = "starredAlbums" or mode = "artist"
        if not SafeOpenSubsonicValue(row.id, 2048) or GetInterface(row.name, "ifString") = invalid or row.name.Trim() = "" then return invalid
        name = row.name
        artist = row.artist
        if mode = "artist" and m.musicArtistName <> "" then artist = m.musicArtistName
        if GetInterface(artist, "ifString") <> invalid and artist.Trim() <> "" then name = artist.Trim() + " — " + name
        return {title:name, action:"musicAlbum", id:row.id, artist:artist}
    else if mode = "playlists"
        if not SafeOpenSubsonicValue(row.id, 2048) or GetInterface(row.name, "ifString") = invalid or row.name.Trim() = "" then return invalid
        return {title:row.name, action:"musicPlaylist", id:row.id}
    else if mode = "album" and GetInterface(row.artist, "ifString") = invalid and m.musicAlbumArtist <> ""
        return MusicTrack({id:row.id, title:row.title, artist:m.musicAlbumArtist}, false, true)
    end if
    return MusicTrack(row, false, true)
end function

function OpenSubsonicHomeRows() as object
    return [
        {title:"Search artist, album, or track", action:"musicSearch"},
        {title:"Browse artists", action:"musicMode", mode:"artists"},
        {title:"Browse albums", action:"musicMode", mode:"albums"},
        {title:"Recent albums", action:"musicMode", mode:"recent"},
        {title:"Most played albums", action:"musicMode", mode:"frequent"},
        {title:"Starred tracks", action:"musicMode", mode:"starredTracks"},
        {title:"Starred albums", action:"musicMode", mode:"starredAlbums"},
        {title:"Starred artists", action:"musicMode", mode:"starredArtists"},
        {title:"Playlists", action:"musicMode", mode:"playlists"},
        {title:"Back to Pleazyng", action:"home"}
    ]
end function

function MusicTrack(row as dynamic, plex as boolean, openSubsonic as boolean) as dynamic
    if GetInterface(row, "ifAssociativeArray") = invalid then return invalid
    if openSubsonic
        if not SafeOpenSubsonicValue(row.id, 2048) then return invalid
        title = row.title
        artist = row.artist
        path = OpenSubsonicPath("", m.mediaToken, "stream", {id:row.id, format:"mp3"})
        format = "mp3"
    else if plex
        if row.type <> "track" or GetInterface(row.Media, "ifArray") = invalid then return invalid
        title = row.title
        artist = row.grandparentTitle
        path = ""
        for each media in row.Media
            if GetInterface(media, "ifAssociativeArray") <> invalid and GetInterface(media.Part, "ifArray") <> invalid
                if media.Part.Count() = 1 and GetInterface(media.Part[0], "ifAssociativeArray") <> invalid
                    key = media.Part[0].key
                    if GetInterface(key, "ifString") <> invalid and CreateObject("roRegex", "^/library/parts/[0-9]+/[0-9]+/file[.](mp3|m4a|flac)$", "i").IsMatch(key)
                        path = key
                        exit for
                    end if
                end if
            end if
        end for
        if path = "" then return invalid
        format = LCase(Right(path, 3))
        if format = "lac" then format = "flac"
        if format = "m4a" then format = "mp4"
    else
        if row.Type <> "Audio" or not RokuID(row.Id, 64) then return invalid
        title = row.Name
        artist = row.AlbumArtist
        path = "/Audio/" + row.Id + "/stream.mp3?AudioCodec=mp3&AudioBitRate=320000"
        format = "mp3"
    end if
    if GetInterface(title, "ifString") = invalid or title.Trim() = "" then return invalid
    if GetInterface(artist, "ifString") <> invalid and artist.Trim() <> "" then title = artist + " — " + title
    if openSubsonic then return {title:title, action:"musicTrack", part:path, format:format, openSubsonicId:row.id, openSubsonicStarred:OpenSubsonicIsStarred(row)}
    return {title:title, action:"musicTrack", part:path, format:format}
end function

sub LoadMusic(page as integer)
    if m.mediaToken = "" or page < 0 or m.request <> invalid then return
    m.musicPage = page
    start = (page * 24).ToStr()
    headers = {}
    if m.mediaSource <> "opensubsonic" then headers = MediaHeaders(m.mediaToken)
    if m.mediaSource = "opensubsonic"
        if m.musicMode = "search"
            path = OpenSubsonicPath(m.server, m.mediaToken, "search3", {query:m.musicQuery, artistCount:"0", albumCount:"0", songCount:"24", songOffset:start})
        else if m.musicMode = "artists"
            path = OpenSubsonicPath(m.server, m.mediaToken, "getArtists", invalid)
        else if m.musicMode = "albums" or m.musicMode = "recent"
            albumType = "alphabeticalByName"
            if m.musicMode = "recent" then albumType = "newest"
            path = OpenSubsonicPath(m.server, m.mediaToken, "getAlbumList2", {type:albumType, size:"24", offset:start})
        else if m.musicMode = "frequent"
            path = OpenSubsonicPath(m.server, m.mediaToken, "getAlbumList2", {type:"frequent", size:"24", offset:start})
        else if Left(m.musicMode, 7) = "starred"
            path = OpenSubsonicPath(m.server, m.mediaToken, "getStarred2", invalid)
        else if m.musicMode = "playlists"
            path = OpenSubsonicPath(m.server, m.mediaToken, "getPlaylists", invalid)
        else if m.musicMode = "playlist"
            if not SafeOpenSubsonicValue(m.musicTarget, 2048) then return
            path = OpenSubsonicPath(m.server, m.mediaToken, "getPlaylist", {id:m.musicTarget})
        else if m.musicMode = "artist"
            if not SafeOpenSubsonicValue(m.musicTarget, 2048) then return
            path = OpenSubsonicPath(m.server, m.mediaToken, "getArtist", {id:m.musicTarget})
        else if m.musicMode = "album"
            if not SafeOpenSubsonicValue(m.musicTarget, 2048) then return
            path = OpenSubsonicPath(m.server, m.mediaToken, "getAlbum", {id:m.musicTarget})
        else
            return
        end if
        SendRequest("music", path, invalid, {"Accept":"application/json"})
        return
    else if m.mediaSource = "plex"
        headers["X-Plex-Container-Start"] = start
        headers["X-Plex-Container-Size"] = "24"
        path = "/library/sections/" + m.plexSection + "/all?type=10&sort=titleSort:asc"
    else
        path = "/Items?userId=" + m.mediaUserId + "&Recursive=true&IncludeItemTypes=Audio&SortBy=SortName&SortOrder=Ascending&Limit=24&StartIndex=" + start
    end if
    SendRequest("music", m.server + path, invalid, headers)
end sub

function MusicRows(data as dynamic, plex as boolean, page as integer, openSubsonic as boolean) as object
    entries = []
    if page > 0 then entries.Push({title:"Previous page", action:"musicPage", page:page - 1})
    if GetInterface(data, "ifAssociativeArray") <> invalid
        rows = invalid
        total = invalid
        mode = "search"
        if openSubsonic
            if GetInterface(m.musicMode, "ifString") <> invalid then mode = m.musicMode
            rows = OpenSubsonicRows(data, mode)
        else if plex and GetInterface(data.MediaContainer, "ifAssociativeArray") <> invalid
            rows = data.MediaContainer.Metadata
            total = data.MediaContainer.totalSize
        else if not plex
            rows = data.Items
            total = data.TotalRecordCount
        end if
        if GetInterface(rows, "ifArray") <> invalid
            displayRows = rows
            localPaging = openSubsonic and (mode = "artists" or mode = "artist" or mode = "album" or mode = "playlist" or Left(mode, 7) = "starred" or mode = "playlists")
            if localPaging
                startIndex = page * 24
                displayRows = []
                for rowIndex = 0 to rows.Count() - 1
                    if rowIndex >= startIndex and displayRows.Count() < 24 then displayRows.Push(rows[rowIndex])
                end for
            end if
            for each row in displayRows
                entry = invalid
                if openSubsonic then entry = OpenSubsonicEntry(row, mode)
                if not openSubsonic then entry = MusicTrack(row, plex, false)
                if entry <> invalid then entries.Push(entry)
            end for
            more = rows.Count() = 24
            if localPaging
                more = (page + 1) * 24 < rows.Count()
            else if Type(total) = "Integer" or Type(total) = "roInt"
                more = rows.Count() > 0 and total > (page + 1) * 24
            end if
            if more then entries.Push({title:"Next page", action:"musicPage", page:page + 1})
        end if
    end if
    if openSubsonic
        if mode = "album" or mode = "artist"
            label = "Star this " + mode
            if m.musicTargetStarred then label = "Unstar this " + mode
            entries.Push({title:label, action:"musicStarTarget"})
        end if
        entries.Push({title:"Search music", action:"musicSearch"})
        entries.Push({title:"Music home", action:"musicHome"})
    else
        entries.Push({title:"Back to libraries", action:"library"})
    end if
    return entries
end function

sub ShowMusic(message as string)
    ShowMenu("Music", message, m.musicRows, "music")
    m.menu.jumpToItem = m.musicIndex
end sub

sub StartMusic(index as integer)
    if m.mediaToken = "" or index < 0 or index >= m.musicRows.Count() then return
    track = m.musicRows[index]
    if track.action <> "musicTrack" then return
    m.musicIndex = index
    original = m.server + track.part
    mapped = RokuPrivateMapURL(m.privateProfile, original)
    certificate = "common:/certs/ca-bundle.crt"
    headers = {}
    if m.mediaSource <> "opensubsonic" then headers = MediaHeaders(m.mediaToken)
    url = original
    if mapped.matched
        certificate = RokuPrivateCertificatePath(m.privateProfile)
        if mapped.blocked or certificate = ""
            ShowMusic("Repair the private connection before playing music.")
            return
        end if
        url = mapped.url
        headers = RokuPrivateHeaders(headers, m.privateProfile, original)
    end if
    PlayAudio({title:track.title, url:url, format:track.format, musicHeaders:RokuPrivateHeaderArray(headers), certificate:certificate, openSubsonicId:track.openSubsonicId})
end sub
