import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const LanMapperApp());
}

enum DeviceType { wan, router, ap, switchDev, cctv, client }

class LanDevice {
  final String id;
  String name;
  DeviceType type;
  String ip;
  String mac;
  String vendor;
  String location;
  String? parentId;
  String linkType;
  String mode;
  bool dhcp;
  List<int> openPorts;
  String banner;
  String note;

  LanDevice({
    required this.id,
    required this.name,
    required this.type,
    required this.ip,
    this.mac = '-',
    this.vendor = '-',
    this.location = 'วง LAN',
    this.parentId,
    this.linkType = 'LAN',
    this.mode = 'Client / Static',
    this.dhcp = false,
    List<int>? openPorts,
    this.banner = '',
    this.note = '',
  }) : openPorts = openPorts ?? [];
}

class TypeVisual {
  final String label;
  final Color color;
  final Color bgColor;
  final IconData icon;
  const TypeVisual(this.label, this.color, this.bgColor, this.icon);
}

const Map<DeviceType, TypeVisual> kTypeVisuals = {
  DeviceType.wan: TypeVisual('WAN / ISP', Color(0xFF0284C7), Color(0xFFE0F2FE), Icons.public),
  DeviceType.router: TypeVisual('ROUTER', Color(0xFF4F46E5), Color(0xFFE0E7FF), Icons.router),
  DeviceType.ap: TypeVisual('AP (Wi-Fi)', Color(0xFF059669), Color(0xFFD1FAE5), Icons.wifi),
  DeviceType.switchDev: TypeVisual('SWITCH', Color(0xFFD97706), Color(0xFFFEF3C7), Icons.hub),
  DeviceType.cctv: TypeVisual('CCTV / NVR', Color(0xFF7C3AED), Color(0xFFEDE9FE), Icons.videocam),
  DeviceType.client: TypeVisual('DEVICE', Color(0xFF475569), Color(0xFFF1F5F9), Icons.devices),
};

class LanMapperApp extends StatelessWidget {
  const LanMapperApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LAN Mapper & Router/AP',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      ),
      home: const LanHomePage(),
    );
  }
}

class LanHomePage extends StatefulWidget {
  const LanHomePage({super.key});

  @override
  State<LanHomePage> createState() => _LanHomePageState();
}

class _LanHomePageState extends State<LanHomePage> {
  int _tabIndex = 0;
  String _subnet = '192.168.1.0/24';
  String _myIp = 'กำลังตรวจสอบ...';
  String _scanPrefix = '192.168.1';
  int _startIp = 1;
  int _endIp = 254;
  bool _isScanning = false;
  bool _cancelScan = false;
  double _scanProgress = 0.0;
  String _scanStatus = 'พร้อมสแกนวง LAN จริงผ่าน Wi-Fi ของมือถือ';
  String? _selectedId;
  DeviceType? _diagramFilter;

  final TextEditingController _prefixCtrl = TextEditingController(text: '192.168.1');
  final TextEditingController _ipSearchCtrl = TextEditingController();
  String _checkedIpQuery = '';

  // Diagnostic state
  String _diagPort = 'wan';
  String _diagDhcp = 'on';
  String _diagSubnet = 'primary';
  String _diagWifi = 'yes';

  List<LanDevice> _devices = [];

  @override
  void initState() {
    super.initState();
    _loadSampleTopology();
    _detectLocalWifiIp();
  }

  @override
  void dispose() {
    _prefixCtrl.dispose();
    _ipSearchCtrl.dispose();
    super.dispose();
  }

  void _loadSampleTopology() {
    _subnet = '192.168.1.0/24';
    _devices = [
      LanDevice(id: 'wan', name: 'Internet / ISP', type: DeviceType.wan, ip: 'Public WAN', vendor: 'Fiber ISP', location: 'จุดเข้าอาคาร', linkType: 'WAN', mode: 'ISP'),
      LanDevice(id: 'r1', name: 'Main Router (Gateway)', type: DeviceType.router, ip: '192.168.1.1', mac: 'DC:2C:6E:10:00:01', vendor: 'MikroTik / ISP Router', location: 'ตู้แร็คชั้น 1', parentId: 'wan', linkType: 'WAN', mode: 'Main Router (NAT)', dhcp: true, openPorts: [53, 80, 443, 8291]),
      LanDevice(id: 'sw1', name: 'PoE Switch 8P', type: DeviceType.switchDev, ip: '192.168.1.2', mac: 'B0:BE:76:22:01:02', vendor: 'TP-Link PoE Switch', location: 'ตู้แร็คชั้น 1', parentId: 'r1', linkType: 'LAN 1G', mode: 'L2 Switch', openPorts: [80]),
      LanDevice(id: 'ap1', name: 'AP-โถงชั้น 1', type: DeviceType.ap, ip: '192.168.1.11', mac: '74:83:C2:AA:11:01', vendor: 'UniFi / Omada AP', location: 'โถงชั้น 1', parentId: 'sw1', linkType: 'PoE', mode: 'AP Mode (Bridge)', openPorts: [80, 443]),
      LanDevice(id: 'ap2', name: 'AP-ชั้น 2', type: DeviceType.ap, ip: '192.168.1.12', mac: '58:69:6C:BB:01:12', vendor: 'Ruijie Reyee AP', location: 'ห้องประชุมชั้น 2', parentId: 'sw1', linkType: 'PoE', mode: 'AP Mode (Bridge)', openPorts: [80]),
      LanDevice(id: 'c1', name: 'เครื่องบันทึก NVR CCTV', type: DeviceType.cctv, ip: '192.168.1.30', mac: '4C:BD:8F:30:11:22', vendor: 'Hikvision NVR', location: 'ห้องควบคุม', parentId: 'sw1', linkType: 'LAN 1G', mode: 'Static IP', openPorts: [80, 554, 8000]),
      LanDevice(id: 'c2', name: 'กล้อง IP หน้าประตู', type: DeviceType.cctv, ip: '192.168.1.31', mac: '3C:EF:8C:22:10:31', vendor: 'Dahua IP Cam', location: 'ประตูทางเข้า', parentId: 'sw1', linkType: 'PoE', mode: 'Static IP', openPorts: [80, 554, 37777]),
    ];
    _selectedId = 'r1';
    _checkedIpQuery = '192.168.1.31';
    _ipSearchCtrl.text = _checkedIpQuery;
  }

  Future<void> _detectLocalWifiIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      String? found;
      for (final iface in interfaces) {
        final lname = iface.name.toLowerCase();
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (_isPrivateIpv4(ip)) {
            if (lname.contains('wlan') || lname.contains('wifi') || lname.contains('en0')) {
              found = ip;
              break;
            }
            found ??= ip;
          }
        }
        if (found != null && (iface.name.toLowerCase().contains('wlan'))) break;
      }
      if (mounted && found != null) {
        final parts = found.split('.');
        final pfx = '${parts[0]}.${parts[1]}.${parts[2]}';
        setState(() {
          _myIp = found!;
          _scanPrefix = pfx;
          _prefixCtrl.text = pfx;
        });
      } else if (mounted) {
        setState(() {
          _myIp = 'ไม่พบ Wi-Fi LAN (กรุณาต่อ Wi-Fi)';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _myIp = 'ไม่สามารถอ่าน IP เครื่องได้';
        });
      }
    }
  }

  bool _isPrivateIpv4(String ip) {
    return ip.startsWith('192.168.') ||
        ip.startsWith('10.') ||
        RegExp(r'^172\.(1[6-9]|2\d|3[0-1])\.').hasMatch(ip);
  }

  // Read /proc/net/arp on Android 10 or older (silently returns empty on Android 11+)
  Future<Map<String, String>> _readAndroidArpTable() async {
    final map = <String, String>{};
    try {
      final f = File('/proc/net/arp');
      if (await f.exists()) {
        final lines = await f.readAsLines();
        for (final line in lines.skip(1)) {
          final cols = line.trim().split(RegExp(r'\s+'));
          if (cols.length >= 4 && cols[3] != '00:00:00:00:00:00') {
            map[cols[0]] = cols[3].toUpperCase();
          }
        }
      }
    } catch (_) {}
    return map;
  }

  Future<bool> _probeTcpPort(String ip, int port, int timeoutMs) async {
    try {
      final s = await Socket.connect(ip, port, timeout: Duration(milliseconds: timeoutMs));
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String> _grabHttpBanner(String ip, int port) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(milliseconds: 420);
    client.badCertificateCallback = (_, __, ___) => true;
    try {
      final scheme = port == 443 ? 'https' : 'http';
      final req = await client.getUrl(Uri.parse('$scheme://$ip:$port/')).timeout(const Duration(milliseconds: 500));
      req.headers.set('User-Agent', 'LanMapper/1.0');
      final res = await req.close().timeout(const Duration(milliseconds: 500));
      final serverHdr = res.headers.value('server') ?? '';
      final chunks = <int>[];
      await for (final c in res) {
        chunks.addAll(c);
        if (chunks.length > 2500) break;
      }
      final body = utf8.decode(chunks, allowMalformed: true);
      final titleMatch = RegExp(r'<title[^>]*>([^<]{1,80})</title>', caseSensitive: false).firstMatch(body);
      final title = titleMatch != null ? titleMatch.group(1)!.trim() : '';
      return [serverHdr, title].where((e) => e.isNotEmpty).join(' | ');
    } catch (_) {
      return '';
    } finally {
      client.close(force: true);
    }
  }

  LanDevice _classifyScannedHost(String ip, String mac, List<int> ports, String banner) {
    final text = '$banner $mac'.toLowerCase();
    final isGwIp = ip.endsWith('.1') || ip.endsWith('.254');

    const routerKw = ['mikrotik', 'router', 'gateway', 'hg8', 'f670', 'huawei', 'zte', 'archer', 'asus', 'gigatex', 'ais', '3bb', 'edgerouter', 'fortigate', 'openwrt', 'pfsense', 'eg105'];
    const apKw = ['unifi', 'uap', 'u6', 'omada', 'eap', 'rap', 'reyee', 'aruba', 'instant on', 'deco', 'mesh', 'access point', 'wap', 'cap'];
    const switchKw = ['switch', 'tl-sg', 'sg10', 'es20', 'poe switch', 'catalyst'];
    const cctvKw = ['hikvision', 'dahua', 'nvr', 'dvr', 'cctv', 'ipcam', 'ip cam', 'ezviz', 'imou', 'tapo', 'uniview', 'web service', 'net surveillance'];

    DeviceType type = DeviceType.client;
    String mode = 'Client / Device';
    bool dhcp = false;
    String vendor = banner.isNotEmpty ? banner : 'LAN Device';

    if (ports.contains(554) || ports.contains(8000) || ports.contains(37777) || cctvKw.any((k) => text.contains(k))) {
      type = DeviceType.cctv;
      mode = 'Static IP / CCTV';
      if (vendor == 'LAN Device') {
        vendor = ports.contains(8000) ? 'Hikvision CCTV/NVR' : ports.contains(37777) ? 'Dahua CCTV/NVR' : 'IP Camera (RTSP)';
      }
    } else if (apKw.any((k) => text.contains(k))) {
      type = DeviceType.ap;
      mode = 'AP Mode (Bridge)';
    } else if (switchKw.any((k) => text.contains(k))) {
      type = DeviceType.switchDev;
      mode = 'L2 Switch';
    } else if (isGwIp || ports.contains(53) || ports.contains(8291) || routerKw.any((k) => text.contains(k))) {
      type = DeviceType.router;
      mode = isGwIp ? 'Main Router (NAT)' : 'Sub-Router (NAT)';
      dhcp = isGwIp || ports.contains(53);
      if (vendor == 'LAN Device') {
        vendor = ports.contains(8291) ? 'MikroTik Router' : (isGwIp ? 'Gateway Router' : 'Router');
      }
    } else if ((ports.contains(80) || ports.contains(443)) && !isGwIp) {
      // Many ceiling APs only expose port 80/443 without DNS port 53
      vendor = banner.isNotEmpty ? banner : 'Web Managed Device / AP';
    }

    final lastOctet = ip.split('.').last;
    String name;
    if (ip == _myIp) {
      name = 'มือถือเครื่องนี้ (.$lastOctet)';
      type = DeviceType.client;
      mode = 'Mobile Device';
      dhcp = false;
    } else if (type == DeviceType.router) {
      name = isGwIp ? 'Main Router (.$lastOctet)' : 'Router (.$lastOctet)';
    } else if (type == DeviceType.ap) {
      name = 'Access Point (.$lastOctet)';
    } else if (type == DeviceType.cctv) {
      name = 'กล้อง CCTV / NVR (.$lastOctet)';
    } else if (type == DeviceType.switchDev) {
      name = 'Switch (.$lastOctet)';
    } else {
      name = 'อุปกรณ์ (.$lastOctet)';
    }

    return LanDevice(
      id: 'scan_$lastOctet',
      name: name,
      type: type,
      ip: ip,
      mac: mac.isEmpty ? '-' : mac,
      vendor: vendor.length > 42 ? '${vendor.substring(0, 41)}…' : vendor,
      location: 'สแกนจาก Wi-Fi จริง',
      linkType: (type == DeviceType.ap || type == DeviceType.cctv) ? 'PoE / Wi-Fi' : 'LAN',
      mode: mode,
      dhcp: dhcp,
      openPorts: ports,
      banner: banner,
      note: ports.isNotEmpty ? 'Open Ports: ${ports.join(', ')}' : '',
    );
  }

  Future<void> _startRealLanScan() async {
    if (_isScanning) return;
    final prefix = _prefixCtrl.text.trim().replaceAll(RegExp(r'[^0-9.]'), '');
    if (prefix.split('.').length != 3) {
      _showSnack('กรุณาระบุวง Subnet 3 หลัก เช่น 192.168.1');
      return;
    }

    setState(() {
      _isScanning = true;
      _cancelScan = false;
      _scanProgress = 0.0;
      _scanPrefix = prefix;
      _scanStatus = 'กำลังสแกน $prefix.$_startIp - $_endIp ...';
    });

    final total = (_endIp - _startIp + 1).clamp(1, 254);
    final foundDevices = <LanDevice>[];
    final probePorts = [80, 443, 53, 554, 8000, 37777, 8291, 8080, 22];
    int completed = 0;

    // Scan in parallel batches of 24 IPs so Android sockets never exhaust or hang
    const batchSize = 24;
    for (int start = _startIp; start <= _endIp; start += batchSize) {
      if (_cancelScan) break;
      final end = (start + batchSize - 1).clamp(_startIp, _endIp);
      final futures = <Future<void>>[];

      for (int oct = start; oct <= end; oct++) {
        final ip = '$prefix.$oct';
        futures.add(() async {
          if (_cancelScan) return;
          final open = <int>[];
          // Fast parallel probe on key ports per host
          final portChecks = await Future.wait(
            probePorts.map((p) async => (await _probeTcpPort(ip, p, 240)) ? p : -1),
          );
          for (final p in portChecks) {
            if (p > 0) open.add(p);
          }

          if (open.isNotEmpty || ip == _myIp) {
            String banner = '';
            if (open.contains(80)) {
              banner = await _grabHttpBanner(ip, 80);
            } else if (open.contains(443)) {
              banner = await _grabHttpBanner(ip, 443);
            }
            foundDevices.add(_classifyScannedHost(ip, '', open, banner));
          }

          completed++;
          if (mounted) {
            setState(() {
              _scanProgress = completed / total;
              _scanStatus = 'สแกนแล้ว $completed/$total IP • พบ ${foundDevices.length} อุปกรณ์';
            });
          }
        }());
      }
      await Future.wait(futures);
    }

    // Merge any ARP entries if available on Android <=10
    final arpMap = await _readAndroidArpTable();
    final foundIps = foundDevices.map((d) => d.ip).toSet();
    for (final d in foundDevices) {
      if (arpMap.containsKey(d.ip)) d.mac = arpMap[d.ip]!;
    }
    for (final entry in arpMap.entries) {
      if (entry.key.startsWith('$prefix.') && !foundIps.contains(entry.key) && !entry.key.endsWith('.255')) {
        foundDevices.add(_classifyScannedHost(entry.key, entry.value, [], ''));
      }
    }

    foundDevices.sort((a, b) => int.parse(a.ip.split('.').last).compareTo(int.parse(b.ip.split('.').last)));

    // Build topology hierarchy: WAN -> Primary Router -> Switch (if any) -> APs/CCTV/Clients
    if (foundDevices.isNotEmpty) {
      final wan = LanDevice(id: 'wan', name: 'Internet / ISP', type: DeviceType.wan, ip: 'Public WAN', vendor: 'ISP', location: 'WAN', linkType: 'WAN', mode: 'ISP');
      final mainRouter = foundDevices.firstWhere(
        (d) => d.type == DeviceType.router,
        orElse: () => foundDevices.first,
      );
      if (mainRouter.type != DeviceType.router && (mainRouter.ip.endsWith('.1') || mainRouter.ip.endsWith('.254'))) {
        mainRouter.type = DeviceType.router;
        mainRouter.mode = 'Main Router (NAT)';
        mainRouter.dhcp = true;
      }
      mainRouter.parentId = 'wan';
      mainRouter.linkType = 'WAN';

      final mainSwitch = foundDevices.where((d) => d.type == DeviceType.switchDev).firstOrNull;
      for (final d in foundDevices) {
        if (d.id == mainRouter.id) continue;
        if (d.type == DeviceType.switchDev) {
          d.parentId = mainRouter.id;
        } else {
          d.parentId = mainSwitch != null ? mainSwitch.id : mainRouter.id;
        }
      }

      if (mounted) {
        setState(() {
          _subnet = '$prefix.0/24';
          _devices = [wan, ...foundDevices];
          _selectedId = mainRouter.id;
          _isScanning = false;
          _scanStatus = 'สแกนเสร็จสิ้น! พบ ${foundDevices.length} อุปกรณ์ในวง $_subnet';
          _tabIndex = 0; // Jump straight to Network Diagram
        });
        _showSnack('สแกน LAN จริงเสร็จสิ้น พบ ${foundDevices.length} อุปกรณ์');
      }
    } else if (mounted) {
      setState(() {
        _isScanning = false;
        _scanStatus = 'ไม่พบอุปกรณ์ที่เปิดพอร์ตในช่วง $prefix.$_startIp-$_endIp (ตรวจสอบว่าต่อ Wi-Fi วงเดียวกัน)';
      });
    }
  }

  List<String> _getHealthAlerts() {
    final alerts = <String>[];
    final dhcpRouters = _devices.where((d) => d.type == DeviceType.router && d.dhcp).toList();
    if (dhcpRouters.length > 1) {
      alerts.add('พบเร้าเตอร์เปิด DHCP ซ้อน ${dhcpRouters.length} ตัว (${dhcpRouters.map((e) => e.ip).join(', ')}) — อาจเกิด Double NAT');
    }
    final ipCounts = <String, int>{};
    for (final d in _devices) {
      if (d.type == DeviceType.wan) continue;
      ipCounts[d.ip] = (ipCounts[d.ip] ?? 0) + 1;
    }
    ipCounts.forEach((ip, count) {
      if (count > 1) alerts.add('พบ IP ชนกัน: $ip ($count อุปกรณ์)');
    });
    return alerts;
  }

  List<String> _classificationReasons(LanDevice d) {
    switch (d.type) {
      case DeviceType.wan:
        return ['จุดเชื่อมต่ออินเทอร์เน็ตภายนอก (ISP)'];
      case DeviceType.router:
        return [
          if (d.ip.endsWith('.1') || d.ip.endsWith('.254')) 'ใช้ IP ตำแหน่ง Gateway (.1 / .254)',
          if (d.openPorts.contains(53)) 'เปิดพอร์ต DNS (53) สำหรับแจกเส้นทางเครือข่าย',
          if (d.openPorts.contains(8291)) 'เปิดพอร์ต Winbox (8291) ของ MikroTik Router',
          if (d.dhcp) 'ทำหน้าที่แจก IP (DHCP Server ON)',
          if (d.openPorts.isEmpty && !d.dhcp) 'ระบุบทบาทเป็นอุปกรณ์จัดเส้นทาง (Router)',
        ];
      case DeviceType.ap:
        return [
          'ทำหน้าที่กระจายสัญญาณ Wi-Fi (Access Point / Bridge)',
          'ปิด DHCP เพื่อรับ IP จากเร้าเตอร์หลักในวง LAN เดียวกัน',
        ];
      case DeviceType.switchDev:
        return ['กระจายพอร์ตสาย LAN / PoE (Layer 2) ไม่ทำ NAT'];
      case DeviceType.cctv:
        return [
          if (d.openPorts.contains(554)) 'เปิดพอร์ต RTSP (554) สำหรับสตรีมภาพกล้อง',
          if (d.openPorts.contains(8000)) 'เปิดพอร์ต Hikvision (8000)',
          if (d.openPorts.contains(37777)) 'เปิดพอร์ต Dahua (37777)',
          'แนะนำตั้ง Static IP นอกช่วง DHCP',
        ];
      case DeviceType.client:
        return ['อุปกรณ์ปลายทางในวง LAN (มือถือ / คอม / NAS / เครื่องพิมพ์)'];
    }
  }

  String _buildLineSummary() {
    final lan = _devices.where((d) => d.type != DeviceType.wan).toList();
    final routers = lan.where((d) => d.type == DeviceType.router).toList();
    final aps = lan.where((d) => d.type == DeviceType.ap).toList();
    final cctvs = lan.where((d) => d.type == DeviceType.cctv).toList();
    final others = lan.where((d) => d.type == DeviceType.switchDev || d.type == DeviceType.client).toList();

    final buf = StringBuffer()
      ..writeln('📡 สรุปผังเครือข่าย LAN ($_subnet)')
      ..writeln('• อุปกรณ์ทั้งหมด: ${lan.length} ตัว')
      ..writeln('• เร้าเตอร์ (Router): ${routers.length} ตัว')
      ..writeln('• แอคเซสพอยต์ (AP): ${aps.length} ตัว')
      ..writeln('• กล้อง CCTV / NVR: ${cctvs.length} ตัว')
      ..writeln('• สวิตช์/อื่นๆ: ${others.length} ตัว\n')
      ..writeln('🔵 Router:');
    for (final r in routers) {
      buf.writeln('  - ${r.name} | ${r.ip} | DHCP: ${r.dhcp ? "ON" : "OFF"}');
    }
    buf.writeln('🟢 Access Point (AP):');
    for (final a in aps) {
      buf.writeln('  - ${a.name} | ${a.ip} | ${a.location}');
    }
    if (cctvs.isNotEmpty) {
      buf.writeln('🟣 กล้อง CCTV / NVR:');
      for (final c in cctvs) {
        buf.writeln('  - ${c.name} | ${c.ip} | ${c.vendor}');
      }
    }
    final alerts = _getHealthAlerts();
    if (alerts.isNotEmpty) {
      buf.writeln('\n⚠️ จุดควรตรวจสอบ:');
      for (final al in alerts) {
        buf.writeln('  - $al');
      }
    }
    return buf.toString();
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 2)),
    );
  }

  void _openDeviceSheet(LanDevice d) {
    final vis = kTypeVisuals[d.type]!;
    final reasons = _classificationReasons(d);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(backgroundColor: vis.bgColor, child: Icon(vis.icon, color: vis.color)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      Text('${d.vendor} • ${d.location}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    ],
                  ),
                ),
                Chip(label: Text(vis.label, style: TextStyle(color: vis.color, fontWeight: FontWeight.bold, fontSize: 11)), backgroundColor: vis.bgColor, side: BorderSide.none),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('เหตุผลการแจกแจงว่าเป็น ${vis.label}:', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 6),
                  ...reasons.map((r) => Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('✓ $r', style: const TextStyle(fontSize: 12)),
                  )),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _infoChip('IP', d.ip),
                _infoChip('MAC', d.mac),
                _infoChip('โหมด', d.mode),
                _infoChip('DHCP', d.dhcp ? 'ON' : 'OFF'),
                if (d.openPorts.isNotEmpty) _infoChip('Ports', d.openPorts.join(', ')),
              ],
            ),
            if (d.type != DeviceType.wan) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openEditDeviceDialog(d);
                      },
                      icon: const Icon(Icons.edit, size: 18),
                      label: const Text('แก้ไข'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _checkedIpQuery = d.ip;
                          _ipSearchCtrl.text = d.ip;
                          _tabIndex = 2;
                        });
                      },
                      icon: const Icon(Icons.search, size: 18),
                      label: const Text('เช็ค IP / RTSP'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoChip(String k, String v) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)),
      child: Text('$k: $v', style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
    );
  }

  void _openEditDeviceDialog([LanDevice? existing, String? presetIp, DeviceType? presetType]) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final ipCtrl = TextEditingController(text: existing?.ip ?? presetIp ?? '$_scanPrefix.20');
    final vendorCtrl = TextEditingController(text: existing?.vendor ?? '');
    final locCtrl = TextEditingController(text: existing?.location ?? '');
    DeviceType selectedType = existing?.type ?? presetType ?? DeviceType.ap;
    bool dhcp = existing?.dhcp ?? (selectedType == DeviceType.router);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'เพิ่มอุปกรณ์ใหม่' : 'แก้ไขอุปกรณ์'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'ชื่ออุปกรณ์ (เช่น AP-ชั้น 2)')),
                const SizedBox(height: 8),
                DropdownButtonFormField<DeviceType>(
                  value: selectedType,
                  decoration: const InputDecoration(labelText: 'ประเภทอุปกรณ์'),
                  items: const [
                    DropdownMenuItem(value: DeviceType.router, child: Text('Router (เร้าเตอร์)')),
                    DropdownMenuItem(value: DeviceType.ap, child: Text('AP (แอคเซสพอยต์)')),
                    DropdownMenuItem(value: DeviceType.switchDev, child: Text('Switch (สวิตช์)')),
                    DropdownMenuItem(value: DeviceType.cctv, child: Text('กล้อง CCTV / NVR')),
                    DropdownMenuItem(value: DeviceType.client, child: Text('อุปกรณ์ปลายทาง (End Device)')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setDlg(() {
                        selectedType = v;
                        dhcp = v == DeviceType.router;
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(controller: ipCtrl, decoration: const InputDecoration(labelText: 'IP Address'), keyboardType: TextInputType.number),
                const SizedBox(height: 8),
                TextField(controller: vendorCtrl, decoration: const InputDecoration(labelText: 'ยี่ห้อ / รุ่น')),
                const SizedBox(height: 8),
                TextField(controller: locCtrl, decoration: const InputDecoration(labelText: 'ตำแหน่งติดตั้ง')),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('เปิดแจก IP (DHCP Server ON)', style: TextStyle(fontSize: 13)),
                  value: dhcp,
                  onChanged: (v) => setDlg(() => dhcp = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  setState(() => _devices.removeWhere((e) => e.id == existing.id));
                  Navigator.pop(ctx);
                  _showSnack('ลบอุปกรณ์แล้ว');
                },
                child: const Text('ลบ', style: TextStyle(color: Colors.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty || ipCtrl.text.trim().isEmpty) return;
                setState(() {
                  if (existing != null) {
                    existing.name = nameCtrl.text.trim();
                    existing.type = selectedType;
                    existing.ip = ipCtrl.text.trim();
                    existing.vendor = vendorCtrl.text.trim().isEmpty ? '-' : vendorCtrl.text.trim();
                    existing.location = locCtrl.text.trim().isEmpty ? '-' : locCtrl.text.trim();
                    existing.dhcp = dhcp;
                    existing.mode = selectedType == DeviceType.router ? 'Router (NAT)' : selectedType == DeviceType.ap ? 'AP Mode (Bridge)' : 'Static / LAN';
                  } else {
                    final parent = _devices.where((d) => d.type == DeviceType.switchDev).firstOrNull ??
                        _devices.where((d) => d.type == DeviceType.router).firstOrNull;
                    _devices.add(LanDevice(
                      id: 'dev_${DateTime.now().millisecondsSinceEpoch}',
                      name: nameCtrl.text.trim(),
                      type: selectedType,
                      ip: ipCtrl.text.trim(),
                      vendor: vendorCtrl.text.trim().isEmpty ? '-' : vendorCtrl.text.trim(),
                      location: locCtrl.text.trim().isEmpty ? '-' : locCtrl.text.trim(),
                      parentId: parent?.id,
                      linkType: (selectedType == DeviceType.ap || selectedType == DeviceType.cctv) ? 'PoE' : 'LAN',
                      mode: selectedType == DeviceType.router ? 'Router (NAT)' : selectedType == DeviceType.ap ? 'AP Mode (Bridge)' : 'Static / LAN',
                      dhcp: dhcp,
                    ));
                  }
                });
                Navigator.pop(ctx);
                _showSnack('บันทึกข้อมูลอุปกรณ์เรียบร้อยแล้ว');
              },
              child: const Text('บันทึก'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lanDevices = _devices.where((d) => d.type != DeviceType.wan).toList();
    final routers = lanDevices.where((d) => d.type == DeviceType.router).length;
    final aps = lanDevices.where((d) => d.type == DeviceType.ap).length;
    final cctvs = lanDevices.where((d) => d.type == DeviceType.cctv).length;
    final alerts = _getHealthAlerts();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('LAN Mapper & Router/AP', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text('วง LAN: $_subnet • อุปกรณ์ ${lanDevices.length} ตัว', style: const TextStyle(fontSize: 11, color: Colors.black54)),
          ],
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'เพิ่มอุปกรณ์',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => _openEditDeviceDialog(),
          ),
          IconButton(
            tooltip: 'คัดลอกสรุปส่ง LINE',
            icon: const Icon(Icons.share),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _buildLineSummary()));
              _showSnack('คัดลอกสรุปผังเครือข่ายพร้อมส่ง LINE แล้ว');
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Compact KPI strip
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(
              children: [
                _kpiBox('Router', '$routers', const Color(0xFF4F46E5), const Color(0xFFE0E7FF)),
                const SizedBox(width: 8),
                _kpiBox('AP', '$aps', const Color(0xFF059669), const Color(0xFFD1FAE5)),
                const SizedBox(width: 8),
                _kpiBox('CCTV', '$cctvs', const Color(0xFF7C3AED), const Color(0xFFEDE9FE)),
                const SizedBox(width: 8),
                _kpiBox('เตือน', '${alerts.length}', alerts.isEmpty ? const Color(0xFF475569) : const Color(0xFFE11D48), alerts.isEmpty ? const Color(0xFFF1F5F9) : const Color(0xFFFFE4E6)),
              ],
            ),
          ),
          if (alerts.isNotEmpty)
            Container(
              width: double.infinity,
              color: const Color(0xFFFFF1F2),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text('⚠️ ${alerts.first}', style: const TextStyle(fontSize: 12, color: Color(0xFFBE123C), fontWeight: FontWeight.w600)),
            ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                _buildDiagramTab(),
                _buildScannerTab(),
                _buildIpCheckerTab(),
                _buildDiagnosticTab(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.account_tree_outlined), selectedIcon: Icon(Icons.account_tree), label: 'ผัง LAN'),
          NavigationDestination(icon: Icon(Icons.radar), selectedIcon: Icon(Icons.radar), label: 'สแกนจริง'),
          NavigationDestination(icon: Icon(Icons.videocam_outlined), selectedIcon: Icon(Icons.videocam), label: 'เช็ค IP/กล้อง'),
          NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check), label: 'แยก Router/AP'),
        ],
      ),
    );
  }

  Widget _kpiBox(String label, String val, Color fg, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Column(
          children: [
            Text(val, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: fg)),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: INTERACTIVE NETWORK DIAGRAM
  // ==========================================
  Widget _buildDiagramTab() {
    // Build hierarchical levels
    final childrenMap = <String, List<LanDevice>>{};
    for (final d in _devices) {
      childrenMap[d.id] = [];
    }
    final roots = <LanDevice>[];
    for (final d in _devices) {
      if (d.parentId != null && childrenMap.containsKey(d.parentId)) {
        childrenMap[d.parentId]!.add(d);
      } else {
        roots.add(d);
      }
    }
    final levels = <List<LanDevice>>[];
    final visited = <String>{};
    void visit(LanDevice n, int depth) {
      if (visited.contains(n.id)) return;
      visited.add(n.id);
      while (levels.length <= depth) {
        levels.add([]);
      }
      levels[depth].add(n);
      for (final c in childrenMap[n.id] ?? <LanDevice>[]) {
        visit(c, depth + 1);
      }
    }
    for (final r in roots) {
      visit(r, 0);
    }

    const cardW = 172.0;
    const cardH = 74.0;
    const hGap = 24.0;
    const vGap = 112.0;

    final maxPerRow = levels.fold<int>(1, (m, r) => r.length > m ? r.length : m);
    final canvasW = (maxPerRow * (cardW + hGap) + 120).clamp(420.0, 2600.0);
    final canvasH = (levels.length * vGap + 140).clamp(480.0, 2000.0);

    final positions = <String, Offset>{};
    for (int depth = 0; depth < levels.length; depth++) {
      final row = levels[depth];
      final rowW = row.length * cardW + (row.length - 1) * hGap;
      final startX = (canvasW - rowW) / 2 + cardW / 2;
      for (int i = 0; i < row.length; i++) {
        positions[row[i].id] = Offset(startX + i * (cardW + hGap), 64 + depth * vGap);
      }
    }

    return Column(
      children: [
        // Filter chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              _filterChip('ทั้งหมด', null),
              _filterChip('Router', DeviceType.router),
              _filterChip('AP', DeviceType.ap),
              _filterChip('Switch', DeviceType.switchDev),
              _filterChip('กล้อง CCTV', DeviceType.cctv),
              _filterChip('อื่นๆ', DeviceType.client),
            ],
          ),
        ),
        Expanded(
          child: InteractiveViewer(
            constrained: false,
            boundaryMargin: const EdgeInsets.all(80),
            minScale: 0.45,
            maxScale: 2.0,
            child: SizedBox(
              width: canvasW,
              height: canvasH,
              child: Stack(
                children: [
                  CustomPaint(
                    size: Size(canvasW, canvasH),
                    painter: _TopologyLinkPainter(_devices, positions, cardH),
                  ),
                  ..._devices.map((d) {
                    final pos = positions[d.id] ?? const Offset(200, 100);
                    final vis = kTypeVisuals[d.type]!;
                    final dimmed = _diagramFilter != null && d.type != _diagramFilter && d.type != DeviceType.wan;
                    return Positioned(
                      left: pos.dx - cardW / 2,
                      top: pos.dy - cardH / 2,
                      child: Opacity(
                        opacity: dimmed ? 0.25 : 1.0,
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _selectedId = d.id);
                            _openDeviceSheet(d);
                          },
                          child: Container(
                            width: cardW,
                            height: cardH,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: d.type == DeviceType.wan ? vis.bgColor : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _selectedId == d.id ? vis.color : vis.color.withValues(alpha: 0.6),
                                width: _selectedId == d.id ? 2.2 : 1.4,
                              ),
                              boxShadow: const [BoxShadow(color: Color(0x140F172A), blurRadius: 8, offset: Offset(0, 3))],
                            ),
                            child: Row(
                              children: [
                                Icon(vis.icon, color: vis.color, size: 22),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                            decoration: BoxDecoration(color: vis.bgColor, borderRadius: BorderRadius.circular(6)),
                                            child: Text(vis.label, style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: vis.color)),
                                          ),
                                          if (d.dhcp) ...[
                                            const SizedBox(width: 4),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                              decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
                                              child: const Text('DHCP', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF92400E))),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                      Text(d.ip, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: Colors.black54)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _filterChip(String label, DeviceType? type) {
    final active = _diagramFilter == type;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: active,
        onSelected: (_) => setState(() => _diagramFilter = type),
      ),
    );
  }

  // ==========================================
  // TAB 2: REAL ANDROID LAN SCANNER
  // ==========================================
  Widget _buildScannerTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE2E8F0))),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('สแกนอุปกรณ์วง LAN จริงผ่าน Wi-Fi มือถือ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.wifi, size: 18, color: Color(0xFF059669)),
                    const SizedBox(width: 6),
                    Expanded(child: Text('IP มือถือเครื่องนี้: $_myIp', style: const TextStyle(fontSize: 13, fontFamily: 'monospace', fontWeight: FontWeight.w600))),
                    TextButton(onPressed: _detectLocalWifiIp, child: const Text('รีเฟรช')),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _prefixCtrl,
                  decoration: const InputDecoration(
                    labelText: 'วง Subnet ที่ต้องการสแกน (3 ชุดแรก)',
                    hintText: 'เช่น 192.168.1',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isScanning ? null : _startRealLanScan,
                        icon: const Icon(Icons.radar),
                        label: Text(_isScanning ? 'กำลังสแกน...' : 'สแกน LAN จริงทันที'),
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                      ),
                    ),
                    if (_isScanning) ...[
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () => setState(() => _cancelScan = true),
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.red, padding: const EdgeInsets.symmetric(vertical: 14)),
                        child: const Text('หยุด'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                if (_isScanning || _scanProgress > 0) ...[
                  LinearProgressIndicator(value: _scanProgress, minHeight: 8, borderRadius: BorderRadius.circular(4)),
                  const SizedBox(height: 8),
                ],
                Text(_scanStatus, style: const TextStyle(fontSize: 12.5, color: Colors.black87)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          color: const Color(0xFFEEF2FF),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: const Padding(
            padding: EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('วิธีที่แอปแยก Router / AP / กล้อง CCTV อัตโนมัติ:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                SizedBox(height: 6),
                Text('• Router: ตรวจ IP .1/.254, พอร์ต DNS (53), Winbox (8291) และ Banner เร้าเตอร์', style: TextStyle(fontSize: 12)),
                Text('• AP: ตรวจ HTTP Banner (UniFi, Omada, Ruijie, Aruba, Deco) ที่ไม่เปิด DNS', style: TextStyle(fontSize: 12)),
                Text('• กล้อง CCTV / NVR: ตรวจพอร์ต RTSP (554), Hikvision (8000), Dahua (37777)', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () {
            setState(() {
              _loadSampleTopology();
              _tabIndex = 0;
            });
            _showSnack('โหลดผังตัวอย่างเรียบร้อยแล้ว');
          },
          icon: const Icon(Icons.refresh),
          label: const Text('โหลดผังตัวอย่าง (Demo)'),
        ),
      ],
    );
  }

  // ==========================================
  // TAB 3: IP & CCTV CHECKER
  // ==========================================
  Widget _buildIpCheckerTab() {
    final prefix = _subnet.split('.').take(3).join('.');
    final matched = _devices.where((d) =>
      d.type != DeviceType.wan &&
      (d.ip == _checkedIpQuery.trim() || d.name.toLowerCase().contains(_checkedIpQuery.trim().toLowerCase()))
    ).firstOrNull;

    final activeByOctet = <int, LanDevice>{};
    for (final d in _devices) {
      if (d.ip.startsWith('$prefix.')) {
        final oct = int.tryParse(d.ip.split('.').last);
        if (oct != null) activeByOctet[oct] = d;
      }
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ipSearchCtrl,
                decoration: const InputDecoration(
                  labelText: 'เช็ค IP อุปกรณ์ปลายทาง หรือ กล้อง CCTV',
                  hintText: 'เช่น 192.168.1.31',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (v) => setState(() => _checkedIpQuery = v),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => setState(() => _checkedIpQuery = _ipSearchCtrl.text),
              child: const Text('เช็ค IP'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E8F0))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: matched != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(kTypeVisuals[matched.type]!.icon, color: kTypeVisuals[matched.type]!.color),
                          const SizedBox(width: 8),
                          Expanded(child: Text('${matched.name} (${matched.ip})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('ประเภท: ${kTypeVisuals[matched.type]!.label} • ยี่ห้อ: ${matched.vendor}', style: const TextStyle(fontSize: 12.5)),
                      if (matched.openPorts.isNotEmpty)
                        Text('พอร์ตที่เปิด: ${matched.openPorts.join(', ')}', style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace', color: Color(0xFF7C3AED))),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () {
                              final rtsp = 'rtsp://admin:password@${matched.ip}:554/Streaming/Channels/101';
                              Clipboard.setData(ClipboardData(text: rtsp));
                              _showSnack('คัดลอกลิงก์ RTSP แล้ว');
                            },
                            icon: const Icon(Icons.copy, size: 16),
                            label: const Text('คัดลอก RTSP'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: 'http://${matched.ip}'));
                              _showSnack('คัดลอกลิงก์หน้าตั้งค่า http://${matched.ip} แล้ว');
                            },
                            icon: const Icon(Icons.link, size: 16),
                            label: const Text('คัดลอก Web IP'),
                          ),
                        ],
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('IP "${_checkedIpQuery.trim()}" ยังว่างอยู่ในผัง', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                      const SizedBox(height: 4),
                      const Text('พร้อมนำไปตั้งเป็น Static IP ให้กล้อง CCTV หรืออุปกรณ์ใหม่', style: TextStyle(fontSize: 12.5)),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: () => _openEditDeviceDialog(null, _checkedIpQuery.trim(), DeviceType.cctv),
                        icon: const Icon(Icons.add),
                        label: const Text('จอง IP นี้เพิ่มกล้อง CCTV'),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 14),
        Text('แผนที่ช่วง IP วง $_subnet (แตะเพื่อเช็ค/จอง):', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 8, mainAxisSpacing: 6, crossAxisSpacing: 6, childAspectRatio: 1.25),
          itemCount: 64,
          itemBuilder: (ctx, idx) {
            final oct = idx + 1;
            final dev = activeByOctet[oct];
            final color = dev != null ? kTypeVisuals[dev.type]!.color : Colors.white;
            final fg = dev != null ? Colors.white : Colors.black54;
            return InkWell(
              onTap: () {
                final ip = '$prefix.$oct';
                setState(() {
                  _checkedIpQuery = ip;
                  _ipSearchCtrl.text = ip;
                });
              },
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: dev != null ? color : const Color(0xFFCBD5E1)),
                ),
                child: Text('.$oct', style: TextStyle(fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: fg)),
              ),
            );
          },
        ),
      ],
    );
  }

  // ==========================================
  // TAB 4: ROUTER VS AP DIAGNOSTIC & LINE SHARE
  // ==========================================
  Widget _buildDiagnosticTab() {
    String badge;
    String desc;
    Color cardColor;
    if (_diagSubnet == 'primary' && _diagDhcp == 'on') {
      badge = 'MAIN ROUTER (เร้าเตอร์หลัก)';
      desc = 'ตั้งค่าถูกต้องแล้ว ทำหน้าที่เป็น Gateway หลักและแจก IP ให้ทั้งวง LAN';
      cardColor = const Color(0xFFE0E7FF);
    } else if (_diagDhcp == 'on' && (_diagSubnet == 'different' || _diagPort == 'wan')) {
      badge = 'SUB-ROUTER (ซ้อนวง / Double NAT)';
      desc = 'กำลังแจก IP ซ้อนอีกวง หากต้องการให้มองเห็นกล้อง/เครื่องพิมพ์วงเดียวกัน ให้ปรับเป็น AP Mode และปิด DHCP';
      cardColor = const Color(0xFFFFE4E6);
    } else if (_diagDhcp == 'off' && _diagWifi == 'yes') {
      badge = 'ACCESS POINT (AP)';
      desc = 'ตั้งค่าถูกต้อง! กระจาย Wi-Fi ในวง LAN เดียวกับเร้าเตอร์หลักโดยไม่ซ้อนวง';
      cardColor = const Color(0xFFD1FAE5);
    } else if (_diagDhcp == 'off' && _diagWifi == 'no') {
      badge = 'SWITCH (สวิตช์)';
      desc = 'กระจายพอร์ตสาย LAN ภายในวงเดียวกันตามปกติ';
      cardColor = const Color(0xFFFEF3C7);
    } else {
      badge = 'ROGUE DHCP (ควรปิด DHCP!)';
      desc = 'เสียบช่อง LAN แต่เปิด DHCP ซ้อน จะทำให้ IP ชนกัน รีบเข้าไปปิด DHCP ทันที';
      cardColor = const Color(0xFFFFE4E6);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('ตัวช่วยเช็คหน้างาน: กล่องนี้คือ Router หรือ AP?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        _segRow('1. เสียบสายต้นทางช่องไหน?', {'wan': 'ช่อง WAN', 'lan': 'ช่อง LAN/PoE'}, _diagPort, (v) => setState(() => _diagPort = v)),
        _segRow('2. เปิดแจก IP (DHCP) ไหม?', {'on': 'เปิด DHCP', 'off': 'ปิด DHCP'}, _diagDhcp, (v) => setState(() => _diagDhcp = v)),
        _segRow('3. วง IP ของลูกข่าย?', {'primary': 'ตัวหลัก ISP', 'same': 'วงเดียวกัน', 'different': 'คนละวง (ซ้อน)'}, _diagSubnet, (v) => setState(() => _diagSubnet = v)),
        _segRow('4. มีกระจาย Wi-Fi ไหม?', {'yes': 'มี Wi-Fi', 'no': 'สาย LAN ล้วน'}, _diagWifi, (v) => setState(() => _diagWifi = v)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: cardColor, borderRadius: BorderRadius.circular(14)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(badge, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 6),
              Text(desc, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: _buildLineSummary()));
            _showSnack('คัดลอกสรุปผังเครือข่ายพร้อมส่ง LINE แล้ว');
          },
          icon: const Icon(Icons.copy),
          label: const Text('คัดลอกสรุปผังเครือข่ายส่ง LINE'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669), padding: const EdgeInsets.symmetric(vertical: 14)),
        ),
      ],
    );
  }

  Widget _segRow(String title, Map<String, String> opts, String current, ValueChanged<String> onSel) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: opts.entries.map((e) => ChoiceChip(
              label: Text(e.value, style: const TextStyle(fontSize: 12)),
              selected: current == e.key,
              onSelected: (_) => onSel(e.key),
            )).toList(),
          ),
        ],
      ),
    );
  }
}

class _TopologyLinkPainter extends CustomPainter {
  final List<LanDevice> devices;
  final Map<String, Offset> positions;
  final double cardH;

  _TopologyLinkPainter(this.devices, this.positions, this.cardH);

  @override
  void paint(Canvas canvas, Size size) {
    for (final d in devices) {
      if (d.parentId == null) continue;
      final p = positions[d.parentId];
      final c = positions[d.id];
      if (p == null || c == null) continue;

      final paint = Paint()
        ..color = d.type == DeviceType.router ? const Color(0xFF4F46E5) : d.type == DeviceType.cctv ? const Color(0xFF7C3AED) : const Color(0xFF94A3B8)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;

      final start = Offset(p.dx, p.dy + cardH / 2);
      final end = Offset(c.dx, c.dy - cardH / 2);
      final midY = (start.dy + end.dy) / 2;
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(start.dx, midY, end.dx, midY, end.dx, end.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
