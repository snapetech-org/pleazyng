import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:xml/xml.dart';

import 'source_transport.dart';

class DlnaDiscoveredDevice {
  const DlnaDiscoveredDevice({required this.name, required this.location});

  final String name;
  final Uri location;
}

/// Best-effort SSDP discovery. Device-description URLs are checked against
/// the responder address and only returned when they expose ContentDirectory.
class DlnaDiscovery {
  DlnaDiscovery({Future<List<InternetAddress>> Function(String host)? lookup})
    : _lookup = lookup ?? ((host) => InternetAddress.lookup(host));

  final Future<List<InternetAddress>> Function(String host) _lookup;
  static const _group = '239.255.255.250';
  static const _port = 1900;
  static const _targets = [
    'urn:schemas-upnp-org:device:MediaServer:1',
    'urn:schemas-upnp-org:service:ContentDirectory:1',
  ];

  Future<List<DlnaDiscoveredDevice>> discover({Duration timeout = const Duration(seconds: 4)}) async {
    RawDatagramSocket? socket;
    StreamSubscription<RawSocketEvent>? subscription;
    final locations = <String, ({Uri location, String responder})>{};
    try {
      final datagramSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket = datagramSocket;
      subscription = datagramSocket.listen((event) {
        if (event != RawSocketEvent.read) return;
        Datagram? datagram;
        while ((datagram = datagramSocket.receive()) != null) {
          final packet = utf8.decode(datagram!.data, allowMalformed: true);
          for (final line in const LineSplitter().convert(packet).skip(1)) {
            final colon = line.indexOf(':');
            if (colon <= 0 || line.substring(0, colon).trim().toLowerCase() != 'location') continue;
            final location = Uri.tryParse(line.substring(colon + 1).trim());
            if (location == null ||
                !const {'http', 'https'}.contains(location.scheme) ||
                location.host.isEmpty ||
                location.userInfo.isNotEmpty ||
                location.hasQuery ||
                location.hasFragment) {
              continue;
            }
            locations[location.toString()] = (location: location, responder: datagram.address.address);
          }
        }
      }, onError: (_) {});
      for (final target in _targets) {
        final request = [
          'M-SEARCH * HTTP/1.1',
          'HOST: $_group:$_port',
          'MAN: "ssdp:discover"',
          'MX: 2',
          'ST: $target',
          '',
          '',
        ].join('\r\n');
        datagramSocket.send(utf8.encode(request), InternetAddress(_group), _port);
      }
      await Future<void>.delayed(timeout);
    } on Object {
      return const [];
    } finally {
      await subscription?.cancel();
      socket?.close();
    }

    final found = await Future.wait(
      locations.values.take(24).map((candidate) => _describe(candidate.location, candidate.responder)),
    );
    final devices = found.whereType<DlnaDiscoveredDevice>().toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return devices;
  }

  /// Fetches one SSDP description only through an address that matched the
  /// datagram sender. The URI hostname remains intact for Host and TLS checks.
  Future<DlnaDiscoveredDevice?> describeLocation(Uri location, String responder) => _describe(location, responder);

  Future<DlnaDiscoveredDevice?> _describe(Uri location, String responder) async {
    try {
      final addresses = await _lookup(location.host).timeout(const Duration(seconds: 2));
      InternetAddress? pinnedAddress;
      for (final address in addresses) {
        if (address.address == responder) {
          pinnedAddress = address;
          break;
        }
      }
      if (pinnedAddress == null) return null;
      final client = _pinnedClient(location, pinnedAddress);
      final transport = SourceTransport(client: client, allowHttp: true);
      try {
        final xml = await transport.text('GET', location, limit: 2 * 1024 * 1024).timeout(const Duration(seconds: 4));
        final document = XmlDocument.parse(xml);
        final elements = _descendants(document).toList();
        final supportsDirectory = elements.any(
          (element) =>
              element.name.local == 'service' &&
              _childText(element, 'serviceType')?.contains(':ContentDirectory:') == true,
        );
        if (!supportsDirectory) return null;
        final name = elements
            .where((element) => element.name.local == 'friendlyName')
            .map((element) => element.innerText.trim())
            .firstWhere((value) => value.isNotEmpty, orElse: () => location.host);
        return DlnaDiscoveredDevice(name: name, location: location);
      } finally {
        transport.close();
      }
    } on Object {
      return null;
    }
  }

  static http.Client _pinnedClient(Uri location, InternetAddress address) {
    final io = HttpClient();
    io.findProxy = (_) => 'DIRECT';
    io.connectionFactory = (uri, proxyHost, proxyPort) {
      if (proxyHost != null || uri.host.toLowerCase() != location.host.toLowerCase() || uri.port != location.port) {
        throw const SocketException('SSDP description origin changed');
      }
      return Socket.startConnect(address, uri.port);
    };
    return IOClient(io);
  }

  static Iterable<XmlElement> _descendants(XmlNode node) sync* {
    for (final child in node.children) {
      if (child is XmlElement) {
        yield child;
        yield* _descendants(child);
      }
    }
  }

  static String? _childText(XmlElement parent, String localName) {
    for (final child in parent.children.whereType<XmlElement>()) {
      if (child.name.local == localName) return child.innerText.trim();
    }
    return null;
  }
}
