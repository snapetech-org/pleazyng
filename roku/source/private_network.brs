' Roku stores only the companion gateway record. WireGuard/Tailscale/Headscale
' state stays in the phone's Pleazyng keystore and is never copied to Roku.
function RokuPrivateOrigin(value as dynamic) as string
    if value = invalid or GetInterface(value, "ifString") = invalid then return ""
    raw = value.Trim()
    lower = LCase(raw)
    schemeEnd = Instr(1, lower, "://")
    if schemeEnd <> 6 and schemeEnd <> 5 then return ""
    scheme = Left(lower, schemeEnd - 1)
    if scheme <> "https" and scheme <> "http" then return ""
    authorityStart = schemeEnd + 3
    authorityEnd = Len(raw) + 1
    for each mark in ["/", "?", "#"]
        found = Instr(authorityStart, raw, mark)
        if found > 0 and found < authorityEnd then authorityEnd = found
    end for
    authority = LCase(Mid(raw, authorityStart, authorityEnd - authorityStart))
    if authority = "" or Instr(1, authority, "@") > 0 or Instr(1, authority, "[") > 0 or Instr(1, authority, "\\") > 0 then return ""
    if not CreateObject("roRegex", "^[a-z0-9.-]+(:[0-9]{1,5})?$", "").IsMatch(authority) then return ""
    colon = Instr(1, authority, ":")
    if colon > 0
        port = Val(Mid(authority, colon + 1))
        if port < 1 or port > 65535 then return ""
    end if
    return scheme + "://" + authority
end function

function RokuPrivateIsIPv4(value as string) as boolean
    if not CreateObject("roRegex", "^[0-9]{1,3}[.][0-9]{1,3}[.][0-9]{1,3}[.][0-9]{1,3}$", "").IsMatch(value) then return false
    parts = value.Tokenize(".")
    if parts.Count() <> 4 then return false
    for each part in parts
        if Val(part) > 255 then return false
    end for
    first = Val(parts[0])
    second = Val(parts[1])
    return first = 10 or (first = 172 and second >= 16 and second <= 31) or (first = 192 and second = 168)
end function

function RokuPrivateHost(value as string) as string
    origin = RokuPrivateOrigin(value)
    if origin = "" then return ""
    schemeEnd = Instr(1, origin, "://")
    authority = Mid(origin, schemeEnd + 3)
    colon = Instr(1, authority, ":")
    if colon > 0 then authority = Left(authority, colon - 1)
    return LCase(authority)
end function

function RokuPrivateValidProfile(profile as dynamic) as boolean
    if profile = invalid or Type(profile) <> "roAssociativeArray" or profile.locked = true then return false
    if profile.v <> 1 or RokuPrivateOrigin(profile.server) = "" then return false
    if Instr(1, profile.server, "?") > 0 or Instr(1, profile.server, "#") > 0 or Instr(1, profile.server, Chr(13)) > 0 or Instr(1, profile.server, Chr(10)) > 0 then return false
    if profile.origin <> RokuPrivateOrigin(profile.server) then return false
    if profile.gateway = invalid or profile.token = invalid or profile.ca = invalid then return false
    if Len(profile.gateway) > 256 or Len(profile.token) < 16 or Len(profile.token) > 128 or Len(profile.ca) > 8192 then return false
    match = CreateObject("roRegex", "^https://([0-9.]+):([0-9]{1,5})/([A-Za-z0-9_-]{16,80})/$", "").Match(profile.gateway)
    if match.Count() <> 4 or not RokuPrivateIsIPv4(match[1]) then return false
    if not Left(profile.ca, 27) = "-----BEGIN CERTIFICATE-----" then return false
    if Instr(1, profile.ca, "-----END CERTIFICATE-----") = 0 then return false
    return true
end function

function RokuPrivateMapURL(profile as dynamic, raw as string) as object
    origin = RokuPrivateOrigin(raw)
    if origin = "" then return {matched:false, blocked:false, url:raw}
    if profile = invalid or Type(profile) <> "roAssociativeArray" then return {matched:false, blocked:false, url:raw}
    profileOrigin = profile.origin
    if profileOrigin = invalid or profileOrigin = "" then return {matched:false, blocked:false, url:raw}
    if origin <> profileOrigin
        if RokuPrivateHost(origin) = RokuPrivateHost(profileOrigin) then return {matched:true, blocked:true, url:""}
        return {matched:false, blocked:false, url:raw}
    end if
    if profile.locked = true or not RokuPrivateValidProfile(profile) then return {matched:true, blocked:true, url:""}
    if Instr(1, raw, "#") > 0 or Instr(1, raw, Chr(13)) > 0 or Instr(1, raw, Chr(10)) > 0 then return {matched:true, blocked:true, url:""}
    authorityEnd = Len(origin) + 1
    pathAndQuery = Mid(raw, authorityEnd)
    if pathAndQuery = "" then pathAndQuery = "/"
    if Left(pathAndQuery, 1) = "?" then pathAndQuery = "/" + pathAndQuery
    if Left(pathAndQuery, 1) <> "/" then return {matched:true, blocked:true, url:""}
    return {matched:true, blocked:false, url:profile.gateway + Mid(pathAndQuery, 2)}
end function

function RokuPrivateHeaders(headers as dynamic, profile as dynamic, raw as string) as object
    result = {}
    if headers <> invalid
        for each key in headers
            result[key] = headers[key]
        end for
    end if
    if profile <> invalid and Type(profile) = "roAssociativeArray" and profile.locked <> true and RokuPrivateValidProfile(profile)
        mapped = RokuPrivateMapURL(profile, raw)
        if mapped.matched and not mapped.blocked then result["X-Pleazyng-Gateway"] = profile.token
    end if
    return result
end function

function RokuPrivateCertificatePath(profile as dynamic) as string
    if not RokuPrivateValidProfile(profile) then return ""
    bytes = CreateObject("roByteArray")
    bytes.FromAsciiString(profile.ca)
    path = "tmp:/pleazyng-private-gateway-ca.pem"
    if not bytes.WriteFile(path) then return ""
    return path
end function

function RokuPrivateLoadProfile() as dynamic
    registry = CreateObject("roRegistrySection", "PleazyngPrivateConnection")
    if not registry.Exists("serverOrigin") then return invalid
    origin = registry.Read("serverOrigin")
    encryptedText = registry.Read("profile")
    if encryptedText = invalid or encryptedText = "" then return {locked:true, origin:origin}
    encrypted = CreateObject("roByteArray")
    encrypted.FromBase64String(encryptedText)
    crypto = CreateObject("roDeviceCrypto")
    clear = crypto.Decrypt(encrypted, "device")
    if clear = invalid then return {locked:true, origin:origin}
    profile = ParseJson(clear.ToAsciiString())
    if profile = invalid or Type(profile) <> "roAssociativeArray" or not RokuPrivateValidProfile(profile) then return {locked:true, origin:origin}
    return profile
end function

function RokuPrivateStoreProfile(profile as object) as boolean
    profile.origin = RokuPrivateOrigin(profile.server)
    if not RokuPrivateValidProfile(profile) then return false
    clear = CreateObject("roByteArray")
    clear.FromAsciiString(FormatJson(profile))
    crypto = CreateObject("roDeviceCrypto")
    encrypted = crypto.Encrypt(clear, "device")
    if encrypted = invalid then return false
    registry = CreateObject("roRegistrySection", "PleazyngPrivateConnection")
    oldOrigin = registry.Read("serverOrigin")
    oldProfile = registry.Read("profile")
    if not registry.Write("profile", encrypted.ToBase64String()) or not registry.Write("serverOrigin", profile.origin) or not registry.Flush()
        if oldProfile = invalid then registry.Delete("profile") else registry.Write("profile", oldProfile)
        if oldOrigin = invalid then registry.Delete("serverOrigin") else registry.Write("serverOrigin", oldOrigin)
        registry.Flush()
        return false
    end if
    return true
end function

function RokuPrivateForgetProfile() as boolean
    registry = CreateObject("roRegistrySection", "PleazyngPrivateConnection")
    registry.Delete("profile")
    registry.Delete("serverOrigin")
    return registry.Flush()
end function

function RokuPrivatePairCode() as object
    info = CreateObject("roDeviceInfo")
    addresses = info.GetIPAddrs()
    host = ""
    for each key in addresses
        candidate = addresses[key]
        if RokuPrivateIsIPv4(candidate) then host = candidate : exit for
    end for
    if host = "" then return invalid
    seed = CreateObject("roByteArray")
    seed.FromAsciiString(info.GetRandomUUID() + info.GetRandomUUID())
    crypto = CreateObject("roDeviceCrypto")
    protected = crypto.Encrypt(seed, "device")
    if protected = invalid then return invalid
    digest = CreateObject("roEVPDigest")
    if digest.Setup("sha256") <> 0 then return invalid
    material = digest.Process(protected)
    if material = invalid or material.Count() <> 32 then return invalid
    key = LCase(material.ToHexString())
    identifier = Left(key, 16)
    port = 40000 + Int(Rnd(20000))
    payload = FormatJson({v:1,host:host,port:port,id:identifier,key:key})
    bytes = CreateObject("roByteArray")
    bytes.FromAsciiString(payload)
    code = "pleazyng-client-gateway-v1:" + RokuPrivateBase64Url(bytes)
    return {host:host,port:port,id:identifier,key:key,code:code}
end function

function RokuPrivateBase64Url(bytes as object) as string
    value = bytes.ToBase64String()
    value = CreateObject("roRegex", "[+]", "").ReplaceAll(value, "-")
    value = CreateObject("roRegex", "/", "").ReplaceAll(value, "_")
    value = CreateObject("roRegex", "=+$", "").ReplaceAll(value, "")
    return value
end function

function RokuPrivateDecode64(value as string) as dynamic
    if Len(value) > 24000 or CreateObject("roRegex", "^[A-Za-z0-9_-]*$", "").IsMatch(value) = false then return invalid
    raw = CreateObject("roRegex", "-", "").ReplaceAll(value, "+")
    raw = CreateObject("roRegex", "_", "").ReplaceAll(raw, "/")
    while (Len(raw) Mod 4) <> 0
        raw += "="
    end while
    bytes = CreateObject("roByteArray")
    bytes.FromBase64String(raw)
    return bytes
end function

function RokuPrivateDecryptEnvelope(envelopeText as string, pair as object) as dynamic
    envelope = ParseJson(envelopeText)
    if envelope = invalid or Type(envelope) <> "roAssociativeArray" or envelope.v <> 1 or envelope.id <> pair.id then return invalid
    iv = RokuPrivateDecode64(envelope.iv)
    ciphertext = RokuPrivateDecode64(envelope.ciphertext)
    suppliedMac = RokuPrivateDecode64(envelope.mac)
    if iv = invalid or ciphertext = invalid or suppliedMac = invalid or iv.Count() <> 16 or ciphertext.Count() < 16 or (ciphertext.Count() Mod 16) <> 0 or suppliedMac.Count() <> 32 then return invalid
    aesKey = CreateObject("roByteArray")
    macKey = CreateObject("roByteArray")
    aesKey.FromHexString(Left(pair.key, 32))
    macKey.FromHexString(Mid(pair.key, 33))
    hmac = CreateObject("roHMAC")
    if hmac.Setup("sha256", macKey) <> 0 then return invalid
    aad = CreateObject("roByteArray")
    aad.FromAsciiString("Pleazyng gateway pairing v1:" + pair.id)
    hmac.Update(aad)
    hmac.Update(iv)
    hmac.Update(ciphertext)
    expectedMac = hmac.Final()
    if expectedMac = invalid or not RokuPrivateConstantEqual(expectedMac, suppliedMac) then return invalid
    cipher = CreateObject("roEVPCipher")
    if cipher.Setup(false, "aes-128-cbc", aesKey.ToHexString(), iv.ToHexString(), 1) <> 0 then return invalid
    clear = cipher.Process(ciphertext)
    if clear = invalid or clear.Count() = 0 or clear.Count() > 12000 then return invalid
    profile = ParseJson(clear.ToAsciiString())
    if profile = invalid or Type(profile) <> "roAssociativeArray" or profile.v <> 1 or profile.id <> pair.id then return invalid
    profile.origin = RokuPrivateOrigin(profile.server)
    if not RokuPrivateValidProfile(profile) then return invalid
    return profile
end function

function RokuPrivateConstantEqual(firstBytes as object, secondBytes as object) as boolean
    if firstBytes.Count() <> secondBytes.Count() then return false
    difference = 0
    for byteIndex = 0 to firstBytes.Count() - 1
        difference = difference + Abs(firstBytes[byteIndex] - secondBytes[byteIndex])
    end for
    return difference = 0
end function
