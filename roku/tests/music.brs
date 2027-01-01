' brs -r roku/tests roku/components/PleazyngScene.brs roku/components/Music.brs roku/tests/music.brs
sub Main()
    audio = {Type:"Audio", Id:"track-4", Name:"Track", AlbumArtist:"Artist"}
    page = MusicRows({Items:[audio, {Type:"Movie"}, {Type:"Audio", Id:"../evil", Name:"Wrong"}], TotalRecordCount:51}, false, 1, false)
    if page.Count() <> 4 or page[0].page <> 0 or page[2].page <> 2 then FailMusic("paging")
    if page[1].part <> "/Audio/track-4/stream.mp3?AudioCodec=mp3&AudioBitRate=320000" or page[1].title <> "Artist — Track" then FailMusic("Jellyfin or Emby")
    part = {key:"/library/parts/124/456/file.m4a"}
    track = {type:"track", title:"Example", Media:[{Part:[part]}]}
    rows = MusicRows({MediaContainer:{Metadata:[track], totalSize:1}}, true, 0, false)
    if rows.Count() <> 2 or rows[0].format <> "mp4" or rows[1].action <> "library" then FailMusic("Plex")
    for each ext in ["mp3", "flac"]
        part.key = "/library/parts/12/34/file." + ext
        if MusicTrack(track, true, false).format <> ext then FailMusic(ext)
    end for
    for each bad in ["https://example.org/a.mp3","/library/parts/1/2/file.mp3?token=x","/library/parts/../file.mp3","/library/parts/1/2/file.exe"]
        part.key = bad
        if MusicTrack(track, true, false) <> invalid then FailMusic("unsafe part")
    end for
    if MusicRows({}, true, 0, false).Count() <> 1 then FailMusic("empty library")

    m.server = "https://music.example.test/subsonic"
    m.mediaToken = "api+/key?&"
    subsonic = {"subsonic-response":{status:"ok", searchResult3:{song:[
        {id:"track/4?one", title:"Example", artist:"Artist"},
        {id:"bad" + Chr(10) + "id", title:"Unsafe"}
    ]}}}
    sonicRows = MusicRows(subsonic, false, 0, true)
    if sonicRows.Count() <> 3 or sonicRows[0].action <> "musicTrack" or sonicRows[1].action <> "musicSearch"
        FailMusic("OpenSubsonic result rows")
    end if
    if sonicRows[0].title <> "Artist — Example" or sonicRows[0].format <> "mp3" or sonicRows[0].openSubsonicId <> "track/4?one" then FailMusic("OpenSubsonic metadata")
    escaped = m.mediaToken.EncodeUriComponent()
    if Instr(1, sonicRows[0].part, "/rest/stream.view?apiKey=" + escaped) <> 1 then FailMusic("OpenSubsonic stream key")
    if Instr(1, sonicRows[0].part, "id=track%2F4%3Fone") = 0 then FailMusic("OpenSubsonic track ID escaping")
    search = OpenSubsonicPath(m.server, m.mediaToken, "search3", {query:"Blue + Train", songCount:"24", songOffset:"0"})
    if Instr(1, search, "/rest/search3.view?apiKey=" + escaped) = 0 or Instr(1, search, "query=Blue%20%2B%20Train") = 0 then FailMusic("OpenSubsonic search escaping")
    scrobble = OpenSubsonicScrobbleBody(m.mediaToken, "track/4?one", "1767225600000")
    if scrobble = invalid or Instr(1, scrobble, "id=track%2F4%3Fone&time=1767225600000&submission=true") <> 1 then FailMusic("OpenSubsonic scrobble values")
    if Instr(1, scrobble, "apiKey=" + escaped) = 0 or Instr(1, scrobble, "&v=1.16.1&c=Pleazyng-Roku&f=json") = 0 then FailMusic("OpenSubsonic scrobble authentication")
    if OpenSubsonicScrobbleBody(m.mediaToken, "bad" + Chr(10) + "id", "1767225600000") <> invalid or OpenSubsonicScrobbleBody(m.mediaToken, "track", "not-a-time") <> invalid then FailMusic("OpenSubsonic scrobble validation")
    if OpenSubsonicIsStarred({}) or OpenSubsonicIsStarred({starred:false}) or not OpenSubsonicIsStarred({starred:"2027-01-01T00:00:00Z"}) then FailMusic("OpenSubsonic favorite state")
    star = OpenSubsonicStarRequest(m.mediaToken, "track/4?one", "track", true)
    if star = invalid or star.path <> "/rest/star.view" or Instr(1, star.body, "apiKey=" + escaped + "&id=track%2F4%3Fone") <> 1 then FailMusic("OpenSubsonic track star POST")
    albumStar = OpenSubsonicStarRequest(m.mediaToken, "album/4", "album", false)
    if albumStar = invalid or albumStar.path <> "/rest/unstar.view" or Instr(1, albumStar.body, "&albumId=album%2F4") = 0 then FailMusic("OpenSubsonic album unstar POST")
    artistStar = OpenSubsonicStarRequest(m.mediaToken, "artist/4", "artist", true)
    if artistStar = invalid or Instr(1, artistStar.body, "&artistId=artist%2F4") = 0 then FailMusic("OpenSubsonic artist star POST")
    if OpenSubsonicStarRequest(m.mediaToken, "track", "playlist", true) <> invalid or OpenSubsonicStarRequest(m.mediaToken, "bad" + Chr(10) + "id", "track", true) <> invalid then FailMusic("OpenSubsonic star validation")
    m.musicMode = "album"
    m.musicTarget = "album/4"
    m.musicTargetStarred = false
    albumRows = MusicRows({"subsonic-response":{status:"ok", album:{id:"album/4", song:[{id:"track/4", title:"Example"}]}}}, false, 0, true)
    if albumRows[1].action <> "musicStarTarget" or albumRows[1].title <> "Star this album" then FailMusic("OpenSubsonic album favorite action")
    m.musicMode = "artist"
    m.musicTarget = "artist/4"
    m.musicTargetStarred = true
    artistRows = MusicRows({"subsonic-response":{status:"ok", artist:{id:"artist/4", album:[{id:"album/4", name:"Example"}]}}}, false, 0, true)
    if artistRows[1].action <> "musicStarTarget" or artistRows[1].title <> "Unstar this artist" then FailMusic("OpenSubsonic artist favorite action")
    manySongs = []
    for index = 1 to 24
        manySongs.Push({id:"track-" + index.ToStr(), title:"Track " + index.ToStr()})
    end for
    nextPage = MusicRows({"subsonic-response":{status:"ok", searchResult3:{song:manySongs}}}, false, 0, true)
    if nextPage[24].action <> "musicPage" or nextPage[24].page <> 1 then FailMusic("OpenSubsonic next page")
    print "Roku music library tests passed"
end sub

sub FailMusic(reason as string)
    print "Failed music test: " + reason
    stop
end sub
