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

function WaitSteamTransfer(port as object, transfer as object, milliseconds as integer) as dynamic
    clock = CreateObject("roTimespan")
    while clock.TotalMilliseconds() < milliseconds and not m.top.quit
        event = Wait(50, port)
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
    start = SteamTransfer(port, invite.origin + "/roku/start", invite.key)
    invite.key = ""
    if not start.AsyncPostFromString("{}")
        m.top.result = "Could not connect to the Steam gateway."
        return
    end if
    event = WaitSteamTransfer(port, start, 5000)
    if event = invalid
        m.top.result = "The Steam gateway did not answer."
        return
    end if
    if event.GetResponseCode() <> 200
        m.top.result = "The Steam gateway rejected the invitation or is already playing."
        return
    end if
    body = ParseJson(event.GetString())
    if body = invalid
        m.top.result = "The Steam gateway returned an invalid session."
        return
    end if
    if GetInterface(body.session, "ifString") = invalid
        m.top.result = "The Steam gateway returned an invalid session."
        return
    end if
    if not CreateObject("roRegex", "^[a-f0-9]{64}$", "i").IsMatch(body.session)
        m.top.result = "The Steam gateway returned an invalid session."
        return
    end if
    frameTransfer = SteamTransfer(port, invite.origin + "/roku/frame", body.session)
    finish = SteamTransfer(port, invite.origin + "/roku/end", body.session)
    body.session = ""
    prefix = "tmp:/pleazyng-game-" + CreateObject("roDateTime").AsSeconds().ToStr() + "-"
    inputPath = prefix + "state.json"
    previous = ""
    failure = ""
    firstFrame = CreateObject("roTimespan")
    serial = 0
    while not m.top.quit
        serial = serial + 1
        path = prefix + serial.ToStr() + ".jpg"
        if not WriteAsciiFile(inputPath, FormatJson({after:m.top.presented, mask:m.top.buttons})) or not frameTransfer.AsyncPostFromFileToFile(inputPath, path)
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
            while m.top.presented < sequence and waitForPoster.TotalMilliseconds() < 1500 and not m.top.quit
                Sleep(10)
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
            if not m.top.quit then failure = "The Steam session ended."
            exit while
        end if
    end while
    if finish.AsyncPostFromString("{}")
        Wait(1000, port)
        finish.AsyncCancel()
    end if
    DeleteFile(inputPath)
    if previous <> "" then DeleteFile(previous)
    m.top.result = failure
end sub
