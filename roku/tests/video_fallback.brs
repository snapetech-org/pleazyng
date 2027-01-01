' brs -r roku/tests roku/components/PleazyngScene.brs roku/tests/video_fallback.brs
sub Main()
    video = {id:"film",sourceId:"a+b&c=d",copies:[]}
    route = LibraryVideoChoice(video, "8000000")
    if Instr(1, LCase(route.path), "mediasourceid=a%2bb%26c%3dd") = 0 then FailVideo("opaque source URL")
    if not VideoSourceID(video.sourceId) or VideoSourceID("a" + Chr(10) + "b") then FailVideo("source ID validation")
    for each provider in ["jellyfin", "emby"]
        cleanup = VideoEncoderRelease(provider, route.path, "owned-1")
        if not cleanup.remove or cleanup.path <> "/Videos/ActiveEncodings?deviceId=PleazyngRoku&playSessionId=owned-1" then FailVideo("encoder release")
        if VideoEncoderRelease(provider, route.path, "") <> invalid then FailVideo("device-wide release")
        if VideoEncoderRelease(provider, "/Videos/film/stream?static=true", "s") <> invalid then FailVideo("direct release")
        if VideoEncoderRelease(provider, route.path, "s&other=1") <> invalid then FailVideo("invalid session")
    end for
    plexPath = "/video/:/transcode/universal/start.m3u8?hasMDE=1"
    cleanup = VideoEncoderRelease("plex", plexPath, "owned-2")
    if cleanup.remove or cleanup.path <> "/video/:/transcode/universal/stop?session=owned-2" then FailVideo("Plex release")
    if VideoEncoderRelease("plex", route.path, "s") <> invalid then FailVideo("wrong provider release")
    if VideoEncoderRelease("plex", "/library/parts/1/1/movie.m3u8", "s") <> invalid then FailVideo("direct HLS release")
    plan = VideoReportPlan(video, false, "session", route.sourceId, true)
    if VideoReport(plan, "paused", 0, 3601) <> invalid then FailVideo("unconfirmed playback")
    startReport = VideoReport(plan, "playing", 0, 3601)
    if startReport.path <> "/Sessions/Playing" or startReport.body.MediaSourceId <> video.sourceId then FailVideo("source report")
    if startReport.body.PlaySessionId <> "session" or startReport.body.PlayMethod <> "Transcode" then FailVideo("conversion report")
    if VideoReport(plan, "playing", 5, 3601) <> invalid then FailVideo("progress throttle")
    pauseReport = VideoReport(plan, "paused", 5.5, 3601)
    if not pauseReport.body.IsPaused or pauseReport.body.PositionTicks <> 55000000 then FailVideo("pause report")
    finalReport = VideoReport(plan, "finished", 0, 0)
    if finalReport.body.PositionTicks <> 36010000000& or finalReport.path <> "/Sessions/Playing/Stopped" then FailVideo("long completion")
    if VideoReport(plan, "stopped", 0, 0) <> invalid then FailVideo("duplicate stop")
    if VideoReportPlan({id:"m",multipart:true},false,"s","src",false) <> invalid then FailVideo("stack progress")
    plan = VideoReportPlan({ratingKey:"42"}, true, "s", invalid, false)
    startReport = VideoReport(plan, "playing", 8, 100)
    finalReport = VideoReport(plan, "stopped", 0, 0)
    if Instr(1, finalReport.path, "ratingKey=42") = 0 or Instr(1, finalReport.path, "state=stopped&time=8000") = 0 then FailVideo("Plex timeline")

    checkpoints = {}
    film = {mediaKey:"film", sourceId:"A", completed:true, resumeSeconds:0}
    SaveVideoCheckpoint(film, checkpoints, 27.5, 100)
    SaveVideoCheckpoint(film, checkpoints, 8.5, 100)
    SaveVideoCheckpoint(film, checkpoints, 100, 100)
    if film.completed or film.resumeSeconds <> 8 then FailVideo("rewatch checkpoint")
    reload = {mediaKey:"film", sourceId:"B", resumeSeconds:4}
    ApplyVideoCheckpoint(reload, checkpoints)
    if reload.resumeSeconds <> 4 then FailVideo("different copy")
    reload.sourceId = "A"
    ApplyVideoCheckpoint(reload, checkpoints)
    if reload.resumeSeconds <> 8 then FailVideo("reopened checkpoint")
    SetVideoDuration(reload, 100000, 45000, 1000)
    ApplyVideoCheckpoint(reload, checkpoints)
    if reload.resumeSeconds <> 0 then FailVideo("different cut")
    SetVideoDuration(reload, 1000000000, 1005000000, 10000000)
    ApplyVideoCheckpoint(reload, checkpoints)
    SaveVideoCheckpoint(reload, checkpoints, 22, 45)
    if reload.resumeSeconds <> 8 then FailVideo("container rounding")
    checkpoints[VideoCheckpointKey(reload)] = {seconds:0, duration:100}
    ApplyVideoCheckpoint(reload, checkpoints)
    if not reload.completed or reload.resumeSeconds <> 0 then FailVideo("completion")
    reload.multipart = true
    SaveVideoCheckpoint(reload, checkpoints, 32, 100)
    if reload.resumeSeconds <> 0 then FailVideo("multipart checkpoint")
    if VideoResumeSeconds(12500, 60000, 1000) <> 12.5 then FailVideo("Plex milliseconds")
    if VideoResumeSeconds(125000000, 600000000, 10000000) <> 12.5 then FailVideo("MediaBrowser ticks")
    if VideoResumeSeconds(36000000000&, 72000000000&, 10000000) <> 3600 then FailVideo("long movie")
    for each offset in [invalid, -1, 0, "12000", true, 60000, 70000]
        if VideoResumeSeconds(offset, 60000, 1000) <> 0 then FailVideo("invalid checkpoint")
    end for
    if VideoResumeSeconds(12500, invalid, 1000) <> 0 then FailVideo("unknown length")
    entry = {id:"movie",sourceId:"original",copies:[],canTranscode:false}
    if LibraryVideoChoice(entry, "8000000") <> invalid then FailVideo("refused encode")
    entry.copies.Push({path:"direct",rank:1,bitrate:1000,format:"mp4"})
    direct = LibraryVideoChoice(entry, "8000000")
    if direct.path <> "direct" or direct.backup <> invalid then FailVideo("direct only")
    entry.Delete("canTranscode")
    if Instr(1, LibraryVideoChoice(entry, "8000000").backup.path, "MediaSourceId=original") = 0 then FailVideo("default encode")
    original = {Id:"one", Bitrate:100, RunTimeTicks:900000000}
    alternate = {Id:"two", Bitrate:100, RunTimeTicks:900000000}
    if not DirectVideoCopy(original, original, 900000000, 2) then FailVideo("retain original")
    if DirectVideoCopy(original, alternate, 900000000, 2) then FailVideo("multipart alternate")
    if not DirectVideoCopy(original, alternate, 900000000, invalid) then FailVideo("eligible alternate")
    alternate.SupportsDirectPlay = " false "
    if DirectVideoCopy(original, alternate, 900000000, 1) then FailVideo("direct play forbidden")
    if SameVideoLength(2000, 2700, 1000) then FailVideo("short clip duration")
    if not SameVideoLength(2000, 2040, 1000) then FailVideo("short clip boundary")
    if SameVideoLength(90000, "90000", 1000) then FailVideo("invalid duration")
    if not SameVideoLength(900000000, 910000000, 10000000) then FailVideo("tick boundary")
    if PlaybackVideoCodec(" HVC1 ") <> "hevc" or PlaybackVideoCodec("H265") <> "hevc" then FailVideo("HEVC aliases")
    if PlaybackVideoCodec("AVC1") <> "h264" then FailVideo("AVC alias")
    if PlaybackVideoCodec("dvhe") <> "" or PlaybackVideoCodec("avc1broken") <> "" then FailVideo("invalid fallback codec")
    tracks = [{streamType:1, default:true}, {streamType:"1", selected:"1", id:2}, {streamType:1, selected:true, id:3}]
    if PlaybackVideo(tracks, true).id <> 2 then FailVideo("selected Plex angle")
    tracks = [{Type:"Video", IsDefault:true, IsExternal:"1"}, {Type:"Video", Index:1}, {Type:"Video", IsDefault:true, Index:2}]
    if PlaybackVideo(tracks, false).Index <> 2 then FailVideo("default internal video")
    if PlaybackVideo([tracks[0]], false) <> invalid then FailVideo("external video only")
    full = {DolbyVision:true, HDR10:true, Hdr10Plus:true, HLG:true}
    pq = {HDR10:true}
    sdr = {}
    if VideoSignalRank({VideoRange:"HDR"}, "hevc", sdr) <> 0 then FailVideo("generic HDR on SDR")
    if VideoSignalRank({VideoRange:"HDR", ColorTransfer:"bt709"}, "hevc", full) <> 0 then FailVideo("HDR with SDR transfer")
    if VideoSignalRank({VideoRange:"HDR", ColorTransfer:" ST2084 "}, "hevc", pq) <> 5 then FailVideo("identified PQ")
    if VideoSignalRank({VideoRange:"HDR10", ColorTransfer:"HLG"}, "hevc", full) <> 0 then FailVideo("conflicting transfer")
    if VideoSignalRank({VideoRange:" HLG "}, "hevc", pq) <> 0 then FailVideo("HLG on PQ only display")
    if VideoSignalRank({VideoRange:"HDR 10"}, "hevc", pq) <> 5 then FailVideo("Emby HDR 10")
    if VideoSignalRank({VideoRangeType:"Unknown", VideoRange:"HDR10+"}, "hevc", full) <> 6 then FailVideo("secondary HDR10+")
    if VideoSignalRank({VideoRangeType:"SDR", VideoRange:"HDR10"}, "h264", full) <> 0 then FailVideo("conflicting range labels")
    if VideoSignalRank({DvProfile:8, VideoRange:"DoViWithHLG"}, "hevc", {HLG:true}) <> 3 then FailVideo("secondary Profile 8 HLG")
    if VideoSignalRank({DvProfile:8, VideoRangeType:"DoViWithEL", VideoRange:"DoViWithHLG"}, "hevc", full) <> 0 then FailVideo("secondary label erased enhancement layer")
    fel = {DvProfile:7, DvBlSignalCompatibilityId:6, DvElPresentFlag:true}
    if VideoSignalRank(fel, "hevc", full) <> 3 then FailVideo("FEL base")
    if VideoSignalRank(fel, "hevc", sdr) <> 0 then FailVideo("FEL rejected for SDR")
    if VideoSignalRank({DOVIProfile:7}, "hevc", full) <> 0 then FailVideo("unknown P7 base")
    if VideoSignalRank({DOVIProfile:5}, "hevc", pq) <> 0 then FailVideo("no P5 base")
    if VideoSignalRank({DOVIProfile:5}, "hevc", full) <> 7 then FailVideo("native P5")
    eight = {DOVIProfile:8, DOVIBLCompatID:1, DOVIBLPresent:true}
    if VideoSignalRank(eight, "hevc", full) <> 7 then FailVideo("native P8")
    if VideoSignalRank(eight, "hevc", pq) <> 3 then FailVideo("P8.1 base")
    eight.DOVIRPUPresent = false
    if VideoSignalRank(eight, "hevc", full) <> 3 then FailVideo("missing RPU")
    eight.DOVIBLCompatID = 2
    if VideoSignalRank(eight, "hevc", sdr) <> 3 then FailVideo("P8.2 base")
    eight.DOVIBLCompatID = 4
    if VideoSignalRank(eight, "hevc", full) <> 3 then FailVideo("P8.4 base")
    if VideoSignalRank(eight, "hevc", pq) <> 0 then FailVideo("P8.4 is HLG")
    eight.DOVIBLPresent = false
    if VideoSignalRank(eight, "hevc", full) <> 0 then FailVideo("missing base")
    if VideoSignalRank({DvProfile:8, DvBlSignalCompatibilityId:4, BlPresentFlag:false}, "hevc", full) <> 0 then FailVideo("absent Jellyfin base")
    if VideoSignalRank({DvProfile:8, DvBlSignalCompatibilityId:4, ElPresentFlag:true}, "hevc", full) <> 0 then FailVideo("unexpected Jellyfin EL")
    if VideoSignalRank({DvProfile:8, DvBlSignalCompatibilityId:1, RpuPresentFlag:false}, "hevc", full) <> 3 then FailVideo("absent Jellyfin RPU")
    if VideoSignalRank({DvProfile:8, DvBlSignalCompatibilityId:2, ColorTransfer:"arib-std-b67"}, "hevc", full) <> 0 then FailVideo("HLG versus SDR")
    if VideoSignalRank({DvProfile:7, DvBlSignalCompatibilityId:6, VideoRangeType:"DOVIWithSDR"}, "hevc", full) <> 0 then FailVideo("P7 versus SDR")
    if VideoSignalRank({DvProfile:7, VideoRangeType:"DOVIWithELHDR10Plus", ElPresentFlag:true}, "hevc", pq) <> 3 then FailVideo("P7 with authored HDR10+")
    if VideoSignalRank({DOVIProfile:8, DOVIBLCompatID:4, DOVIRPUPresent:"0"}, "hevc", full) <> 3 then FailVideo("text flag")
    if VideoSignalRank({DOVIProfile:8, DOVIBLCompatID:1, DOVIBLPresent:0}, "hevc", full) <> 0 then FailVideo("numeric flag")
    if VideoSignalRank({CodecTagString:"dvhe.05.06", ColorTransfer:"smpte2084"}, "hevc", pq) <> 0 then FailVideo("unidentified Dolby stream")
    if VideoSignalRank({codecID:" DVHE.05.06 ", colorTrc:"smpte2084"}, "hevc", pq) <> 0 then FailVideo("Plex codec ID")
    if VideoSignalRank({CodecTag:"dvav.09.05"}, "h264", sdr) <> 0 then FailVideo("AVC Dolby tag")
    if VideoDolbyTag("dvhevc") or not VideoDolbyTag("dav1.10.08") then FailVideo("Dolby tag boundary")
    if VideoSignalRank({VideoRange:" Dolby Vision ", ColorTransfer:"smpte2084"}, "hevc", pq) <> 0 then FailVideo("Dolby range only")
    if VideoSignalRank({VideoRangeType:"HDR10", VideoRange:"DoViWithHLG"}, "hevc", pq) <> 0 then FailVideo("secondary Dolby range")
    if VideoSignalRank({VideoRangeType:"Dolby Vision", ColorTransfer:"smpte2084"}, "hevc", pq) <> 0 then FailVideo("Dolby range type")
    if VideoSignalRank({RpuPresentFlag:true}, "hevc", full) <> 0 then FailVideo("Jellyfin RPU only")
    if VideoSignalRank({VideoRangeType:"HDR10Plus", ColorTransfer:"arib-std-b67"}, "hevc", full) <> 0 then FailVideo("HLG versus HDR10+")
    if VideoSignalRank({VideoRangeType:"HLG", ColorTransfer:"smpte2084"}, "hevc", full) <> 0 then FailVideo("PQ versus HLG")
    if VideoSignalRank({VideoRangeType:"SDR", ColorTransfer:"smpte2084"}, "hevc", full) <> 0 then FailVideo("PQ versus SDR")
    if VideoSignalRank({VideoRangeType:"hlg", ColorTransfer:"ARIB-STD-B67"}, "hevc", full) <> 4 then FailVideo("HLG case")
    plus = {VideoRangeType:"HDR10Plus"}
    if VideoSignalRank(plus, "hevc", full) <> 6 then FailVideo("HDR10+")
    if VideoSignalRank(plus, "hevc", pq) <> 5 then FailVideo("HDR10+ compatible PQ")
    if VideoSignalRank(plus, "hevc", invalid) <> 0 then FailVideo("unknown display")
    if VideoSignalRank({colorTrc:"arib-std-b67"}, "hevc", pq) <> 0 then FailVideo("HLG")
    if VideoSignalRank({}, "h264", sdr) <> 1 then FailVideo("plain H264")
    if VideoSignalRank({}, "hevc", sdr) <> 2 then FailVideo("plain HEVC")

    if VideoSignalRank({DOVIRPUPresent:true}, "hevc", sdr) <> 0 then FailVideo("unknown Dolby base")
    if VideoSignalRank({VideoRangeType:"HLG"}, "hevc", full) <> 4 then FailVideo("HLG supported")
    copies = [
        {path:"dv", rank:7, duration:91000, bitrate:10000000, format:"mkv"}
        {path:"plus", rank:6, duration:90000, bitrate:7000000, format:"mp4"}
        {path:"plus", rank:5, duration:90000, bitrate:7000000, format:"mp4"}
        {path:"short", rank:5, duration:88999, bitrate:4000000, format:"mp4"}
        {path:"pq", rank:5, duration:90000, bitrate:6000000, format:"mp4"}
        {path:"hlg", rank:4, duration:91000, bitrate:5000000, format:"mp4"}
        {path:"unknown", rank:3, bitrate:5000000, format:"mp4"}
        {path:"sdr", rank:1, duration:91000, bitrate:3000000, format:"mp4"}
    ]
    encode = {path:"server", format:"hls"}
    choice = VideoAlternates(copies, 8000000, 1000, encode)
    for each expected in ["plus", "pq", "hlg", "sdr", "server"]
        if choice = invalid or choice.path <> expected then FailVideo("retry order")
        choice = choice.backup
    end for
    if choice <> invalid or copies[1].backup <> invalid then FailVideo("chain retained")
    choice = VideoAlternates(copies, 0, 1000, invalid)
    if choice.path <> "dv" or choice.backup.path <> "plus" or choice.backup.backup.path <> "pq" then FailVideo("unlimited")
    choice = VideoAlternates(copies, 1000000, 1000, encode)
    if choice.path <> "server" then FailVideo("bitrate limit")
    copies.Push({path:"other", rank:7, duration:120000, bitrate:1000000, format:"mp4"})
    choice = VideoAlternates(copies, 8000000, 1000, encode)
    if choice.path <> "plus" then FailVideo("wrong edition")
    ' brs 0.45 exposes an HEVC decoder and no HDR display capabilities.
    plex = {Media: [
        {videoCodec:"hevc", container:"mkv", duration:90000, Part:[{key:"/library/parts/1/2/movie.mkv", Stream:[{streamType:1, DOVIProfile:5}]}]}
        {videoCodec:"hevc", container:"mp4", duration:90000, Part:[{key:"https://other/movie.mp4"}]}
        {videoCodec:"h264", container:"mp4", duration:90000, Part:[{key:"/library/parts/2/2/movie.mp4"}]}
        {videoCodec:"hevc", container:"mkv", duration:90000, Part:[{key:"/library/parts/3/2/movie.mkv"}]}
    ]}
    choice = PlexVideoChoice(plex)
    if choice.path <> "/library/parts/3/2/movie.mkv" then FailVideo("Plex selection")
    if choice.backup.path <> "/library/parts/2/2/movie.mp4" or choice.backup.backup <> invalid then FailVideo("Plex fallback")
    plex.ratingKey = "456"
    choice = PlexVideoChoice(plex)
    if choice.backup.backup.format <> "hls" or choice.backup.backup.backup <> invalid then FailVideo("Plex final conversion")
    plex.Media[2].duration = 120000
    plex.Media[3].duration = 120000
    choice = PlexVideoChoice(plex)
    if choice.format <> "hls" or choice.backup <> invalid then FailVideo("Plex incompatible original")
    if Instr(1, choice.path, "/video/:/transcode/universal/start.m3u8?") <> 1 then FailVideo("Plex endpoint")
    if Instr(1, choice.path, "path=%2Flibrary%2Fmetadata%2F456&mediaIndex=0&partIndex=0") = 0 then FailVideo("Plex version")
    if Instr(1, choice.path, "directPlay=0&directStream=0&directStreamAudio=0") = 0 then FailVideo("Plex reencode")
    if Instr(1, choice.path, "videoCodec%3Dh264%26audioCodec%3Daac") = 0 then FailVideo("Plex target")
    plex.ratingKey = "123&partIndex=1"
    if PlexVideoChoice(plex) <> invalid then FailVideo("Plex invalid rating key")
    plex.ratingKey = "456"
    plex.Media[0].Part.Push({key:"/library/parts/5/2/stack.mkv"})
    if PlexVideoChoice(plex) <> invalid then FailVideo("Plex multipart conversion")
    print "Roku Dolby Vision, HDR and SDR selection and retry chains passed"
end sub

sub FailVideo(reason as string)
    print "Video fallback failed at " + reason
    ' Produce a nonzero interpreter exit for failed assertions.
    invalidTest = invalid
    invalidTest.fail()
end sub
