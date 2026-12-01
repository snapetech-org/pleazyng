sub Init()
    m.top.functionName = "RunSteamSession"
end sub

function SteamTransfer(port as object, url as string, key as string) as object
    request = CreateObject("roUrlTransfer")
    request.SetMessagePort(port)
    request.SetCertificatesFile("common:/certs/ca-bundle.crt")
    request.EnableHostVerification(true)
    request.EnablePeerVerification(true)
    request.AddHeader("Authorization", "Bearer " + key)
    request.AddHeader("Content-Type", "application/json")
    request.SetUrl(url)
    return request
end function

sub StopSteamAudio()
    if m.audioTransfer <> invalid then m.audioTransfer.AsyncCancel()
    m.audioTransfer = invalid
    if m.audioSlots <> invalid
        for each sound in m.audioSlots
            sound.control = "stop"
            sound.uri = ""
        end for
    end if
    m.audioPlaying = invalid
    m.audioNext = invalid
    if m.audioRequest <> invalid then DeleteFile(m.audioRequest)
    if m.audioPath <> invalid then DeleteFile(m.audioPath)
    if m.audioPlayingPath <> invalid then DeleteFile(m.audioPlayingPath)
end sub

sub ReceiveSteamAudio(event as object)
    m.audioPending = false
    if event.GetResponseCode() = 204
        DeleteFile(m.audioPath)
        return
    end if
    if event.GetResponseCode() <> 200
        StopSteamAudio()
        return
    end if
    headers = event.GetResponseHeaders()
    sequence = 0
    for each name in headers
        if LCase(name) = "x-audio-sequence" then sequence = Val(headers[name])
    end for
    data = CreateObject("roByteArray")
    if sequence <= m.audioAfter or sequence > 2147483647 or not data.ReadFile(m.audioPath) or data.Count() <> 19244
        StopSteamAudio()
        return
    end if
    m.audioAfter = sequence
    m.audioNext = m.audioSlots[m.audioSlotIndex]
    m.audioNext.uri = m.audioPath
    m.audioLoadClock.Mark()
end sub

sub PumpSteamAudio()
    if m.audioTransfer = invalid or m.top.presented = 0 or m.top.quit then return
    if m.audioPending and m.audioNetworkClock.TotalMilliseconds() > 800
        StopSteamAudio()
        return
    end if
    if m.audioNext <> invalid
        if m.audioNext.loadStatus = "failed" or m.audioLoadClock.TotalMilliseconds() >= 400
            StopSteamAudio()
            return
        end if
        if m.audioNext.loadStatus <> "ready" then return
        if m.audioPlaying <> invalid
            played = m.audioPlayClock.TotalMilliseconds()
            if played < 100 or (played < 135 and m.audioPlaying.state = "playing") then return
            m.audioPlaying.control = "stop"
            m.audioPlaying.uri = ""
            DeleteFile(m.audioPlayingPath)
        end if
        m.audioPlaying = m.audioNext
        m.audioPlayingPath = m.audioPath
        m.audioNext = invalid
        m.audioSlotIndex = 1 - m.audioSlotIndex
        m.audioPlaying.control = "play"
        m.audioPlayClock.Mark()
    end if
    if not m.audioPending
        m.audioSerial = m.audioSerial + 1
        m.audioPath = m.audioPrefix + m.audioSerial.ToStr() + ".wav"
        if not WriteAsciiFile(m.audioRequest, FormatJson({after:m.audioAfter})) or not m.audioTransfer.AsyncPostFromFileToFile(m.audioRequest, m.audioPath)
            StopSteamAudio()
            return
        end if
        m.audioPending = true
        m.audioNetworkClock.Mark()
    end if
end sub

function NextSteamEvent(port as object, milliseconds as integer) as dynamic
    if m.audioTransfer <> invalid and milliseconds > 10 then milliseconds = 10
    event = Wait(milliseconds, port)
    if m.audioTransfer <> invalid and Type(event) = "roUrlEvent"
        if event.GetSourceIdentity() = m.audioTransfer.GetIdentity()
            ReceiveSteamAudio(event)
            event = invalid
        end if
    end if
    PumpSteamAudio()
    if m.inputTransfer = invalid then return event

    if Type(event) = "roSGNodeEvent"
        if event.GetField() = "buttons"
            mask = event.GetData()
            if mask <> m.lastButtons
                if m.inputQueue.Count() >= 16
                    ' Release held buttons if the connection cannot keep up.
                    m.inputQueue = [0]
                end if
                m.inputQueue.Push(mask)
                m.lastButtons = mask
            end if
        end if
        event = invalid
    else if Type(event) = "roUrlEvent"
        if event.GetSourceIdentity() = m.inputTransfer.GetIdentity()
            m.inputPending = false
            if event.GetResponseCode() <> 204 then m.inputFailed = true
            event = invalid
        end if
    end if

    if m.inputPending and m.inputClock.TotalMilliseconds() > 1800
        m.inputTransfer.AsyncCancel()
        m.inputFailed = true
    end if
    if not m.inputPending and not m.inputFailed and not m.top.quit and m.inputQueue.Count() > 0
        m.inputPending = m.inputTransfer.AsyncPostFromString(FormatJson({mask:m.inputQueue.Shift()}))
        m.inputClock.Mark()
        if not m.inputPending then m.inputFailed = true
    end if
    return event
end function

function WaitSteamTransfer(port as object, transfer as object, milliseconds as integer) as dynamic
    clock = CreateObject("roTimespan")
    while clock.TotalMilliseconds() < milliseconds and not m.top.quit and not m.inputFailed
        event = NextSteamEvent(port, 50)
        if Type(event) = "roUrlEvent"
            if event.GetSourceIdentity() = transfer.GetIdentity() then return event
        end if
    end while
    transfer.AsyncCancel()
    return invalid
end function

sub RunSteamSession()
    invite = m.top.invite
    m.top.invite = {}
    port = CreateObject("roMessagePort")
    m.inputTransfer = invalid
    m.inputFailed = false
    m.audioTransfer = invalid
    m.audioSlots = invalid
    m.audioRequest = invalid
    m.audioPath = invalid
    m.audioPlayingPath = invalid
    m.audioPlaying = invalid
    m.audioNext = invalid
    start = SteamTransfer(port, invite.origin + "/roku/start", invite.key)
    invite.key = ""
    requestBody = {audio:true}
    if invite.mode = "moonlight" then requestBody.mode = invite.mode
    if not start.AsyncPostFromString(FormatJson(requestBody))
        m.top.result = "Could not connect to the game gateway."
        return
    end if
    event = WaitSteamTransfer(port, start, 5000)
    if event = invalid
        m.top.result = "The game gateway did not answer."
        return
    end if
    if event.GetResponseCode() <> 200
        m.top.result = "The game gateway rejected the invitation or is already playing."
        return
    end if
    body = ParseJson(event.GetString())
    if body = invalid
        m.top.result = "The game gateway returned an invalid session."
        return
    end if
    if GetInterface(body.session, "ifString") = invalid
        m.top.result = "The game gateway returned an invalid session."
        return
    end if
    if not CreateObject("roRegex", "^[a-f0-9]{64}$", "i").IsMatch(body.session)
        m.top.result = "The game gateway returned an invalid session."
        return
    end if
    frameTransfer = SteamTransfer(port, invite.origin + "/roku/frame", body.session)
    finish = SteamTransfer(port, invite.origin + "/roku/end", body.session)
    m.inputTransfer = SteamTransfer(port, invite.origin + "/roku/input", body.session)
    m.inputPending = false
    m.inputQueue = []
    m.lastButtons = 0
    m.inputClock = CreateObject("roTimespan")
    m.top.ObserveField("buttons", port)
    prefix = "tmp:/pleazyng-game-" + CreateObject("roDateTime").AsSeconds().ToStr() + "-"
    if GetInterface(body.audio, "ifBoolean") <> invalid and body.audio = true and m.top.sound1 <> invalid and m.top.sound2 <> invalid
        m.audioSlots = [m.top.sound1, m.top.sound2]
        m.audioSlotIndex = 0
        m.audioTransfer = SteamTransfer(port, invite.origin + "/roku/audio", body.session)
        m.audioPrefix = prefix
        m.audioRequest = prefix + "audio.json"
        m.audioPending = false
        m.audioAfter = 0
        m.audioSerial = 0
        m.audioPlayClock = CreateObject("roTimespan")
        m.audioLoadClock = CreateObject("roTimespan")
        m.audioNetworkClock = CreateObject("roTimespan")
    end if
    body.session = ""
    inputPath = prefix + "state.json"
    previous = ""
    failure = ""
    firstFrame = CreateObject("roTimespan")
    serial = 0
    while not m.top.quit and not m.inputFailed
        serial = serial + 1
        path = prefix + serial.ToStr() + ".jpg"
        if not WriteAsciiFile(inputPath, FormatJson({after:m.top.presented})) or not frameTransfer.AsyncPostFromFileToFile(inputPath, path)
            failure = "Could not request the next game frame."
            exit while
        end if
        event = WaitSteamTransfer(port, frameTransfer, 2500)
        if event = invalid
            if not m.top.quit then failure = "The game connection timed out."
            DeleteFile(path)
            exit while
        end if
        if event.GetResponseCode() = 204
            DeleteFile(path)
            if firstFrame.TotalMilliseconds() >= 60000
                failure = "No game frames arrived."
                exit while
            end if
        else if event.GetResponseCode() = 200
            headers = event.GetResponseHeaders()
            sequence = 0
            for each name in headers
                if LCase(name) = "x-frame-sequence" then sequence = Val(headers[name])
            end for
            if sequence <= m.top.presented or sequence > 2147483647
                failure = "The gateway sent an invalid frame sequence."
                DeleteFile(path)
                exit while
            end if
            m.top.frame = {sequence:sequence, uri:path}
            waitForPoster = CreateObject("roTimespan")
            while m.top.presented < sequence and waitForPoster.TotalMilliseconds() < 1500 and not m.top.quit and not m.inputFailed
                NextSteamEvent(port, 10)
            end while
            if previous <> "" then DeleteFile(previous)
            previous = path
            if m.top.presented < sequence and not m.top.quit
                failure = "Roku could not display a game frame."
                exit while
            end if
            firstFrame.Mark()
        else
            DeleteFile(path)
            if not m.top.quit then failure = "The game session ended."
            exit while
        end if
    end while
    m.top.UnobserveField("buttons")
    StopSteamAudio()
    m.inputTransfer.AsyncCancel()
    m.inputTransfer = invalid
    if m.inputFailed and not m.top.quit then failure = "The game controller connection ended."
    if finish.AsyncPostFromString("{}")
        Wait(1000, port)
        finish.AsyncCancel()
    end if
    DeleteFile(inputPath)
    if previous <> "" then DeleteFile(previous)
    m.top.result = failure
end sub
