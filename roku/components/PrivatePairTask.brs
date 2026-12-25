sub Init()
    m.top.functionName = "RunPrivatePair"
end sub

sub RunPrivatePair()
    pair = RokuPrivatePairCode()
    if pair = invalid
        m.top.result = {ok:false, message:"Roku could not create a secure pairing code."}
        return
    end if
    listener = CreateObject("roStreamSocket")
    port = CreateObject("roMessagePort")
    address = CreateObject("roSocketAddress")
    address.SetPort(pair.port)
    listener.SetAddress(address)
    listener.SetMessagePort(port)
    listener.NotifyReadable(true)
    if not listener.Listen(1)
        listener.Close()
        m.top.result = {ok:false, message:"Roku could not open its one-time pairing listener."}
        return
    end if
    m.top.pairCode = pair.code
    m.top.pairId = pair.id
    m.top.status = "Waiting for Pleazyng on your phone…"
    timeout = CreateObject("roTimespan")
    connection = invalid
    receivedHex = ""
    expected = 0
    finished = false
    while not finished and not m.top.cancel and timeout.TotalMilliseconds() < 180000
        event = Wait(1000, port)
        if Type(event) = "roSocketEvent"
            if connection = invalid and event.GetSocketID() = listener.GetID()
                connection = listener.Accept()
                if connection <> invalid
                    connection.SetMessagePort(port)
                    connection.NotifyReadable(true)
                    m.top.status = "Phone connected. Receiving encrypted profile…"
                end if
            else if connection <> invalid and event.GetSocketID() = connection.GetID()
                if not connection.IsReadable()
                    if not connection.EOK() then finished = true
                else
                    chunk = CreateObject("roByteArray")
                    chunk[4095] = 0
                    count = connection.Receive(chunk, 0, chunk.Count())
                    if count <= 0
                        finished = true
                    else
                        receivedHex += Left(chunk.ToHexString(), count * 2)
                        if Len(receivedHex) > 32776
                            finished = true
                        else
                            if expected = 0 and Len(receivedHex) >= 8
                                expected = RokuPrivateHexNumber(Left(receivedHex, 8))
                                if expected < 1 or expected > 16384 then finished = true
                            end if
                            if not finished and expected > 0 and Len(receivedHex) >= 8 + expected * 2
                                if Len(receivedHex) <> 8 + expected * 2
                                    finished = true
                                else
                                    payload = CreateObject("roByteArray")
                                    payload.FromHexString(Mid(receivedHex, 9, expected * 2))
                                    profile = RokuPrivateDecryptEnvelope(payload.ToAsciiString(), pair)
                                    if profile = invalid
                                        response = CreateObject("roByteArray")
                                        response.FromAsciiString("NO")
                                        connection.Send(response, 0, response.Count())
                                        m.top.result = {ok:false, message:"Pairing data was not valid. Start a new pairing code."}
                                    else if not RokuPrivateStoreProfile(profile)
                                        response = CreateObject("roByteArray")
                                        response.FromAsciiString("NO")
                                        connection.Send(response, 0, response.Count())
                                        m.top.result = {ok:false, message:"Roku could not securely save this connection."}
                                    else
                                        response = CreateObject("roByteArray")
                                        response.FromAsciiString("OK")
                                        connection.Send(response, 0, response.Count())
                                        m.top.result = {ok:true, message:"Private connection paired and encrypted on this Roku."}
                                    end if
                                    finished = true
                                end if
                            end if
                        end if
                    end if
                end if
            end if
        end if
    end while
    if connection <> invalid then connection.Close()
    listener.Close()
    if m.top.cancel then
        m.top.result = {ok:false, message:"Pairing cancelled."}
    else if timeout.TotalMilliseconds() >= 180000
        m.top.result = {ok:false, message:"Pairing expired. Open a new code to try again."}
    end if
end sub

function RokuPrivateHexNumber(value as string) as integer
    result = 0
    for index = 1 to Len(value)
        digit = Instr(1, "0123456789ABCDEF", Mid(value, index, 1)) - 1
        if digit < 0 then return -1
        result = result * 16 + digit
    end for
    return result
end function
