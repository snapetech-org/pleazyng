sub Init()
    m.top.functionName = "RunRequest"
end sub

sub RunRequest()
    args = m.top.request
    m.top.request = {}
    transfer = CreateObject("roUrlTransfer")
    port = CreateObject("roMessagePort")
    transfer.SetMessagePort(port)
    transfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    transfer.EnablePeerVerification(true)
    transfer.EnableHostVerification(true)
    transfer.SetUrl(args.url)
    transfer.AddHeader("Accept", "application/json")
    if args.headers <> invalid then transfer.SetHeaders(args.headers)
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
        response.data = ParseJson(event.GetString())
    end if
    m.top.result = response
end sub
