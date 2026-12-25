# Roku third-party notices

## QR Code generator BrightScript

Pleazyng includes the BrightScript QR Code Model 2 generator from
[paramount-engineering/QR-Code-generator-brightscript](https://github.com/paramount-engineering/QR-Code-generator-brightscript),
pinned at commit `b5a48b96620e6603078053c8fe7500a23f152b5c`. Its repository
states that the BrightScript implementation derives from
[Project Nayuki's QR Code generator](https://github.com/nayuki/QR-Code-generator).
Copyright (c) 2022 Paramount. Both source notices are retained here, and the
MIT license is included at
[`licenses/QR-Code-generator-brightscript-MIT.txt`](licenses/QR-Code-generator-brightscript-MIT.txt).

Pleazyng removed the upstream component's debug print of QR contents before
using it for private pairing codes. Pairing data is still treated as a secret:
the QR is shown only for the one-time local handshake and is never logged.
