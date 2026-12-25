import 'dart:io';
import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

Future<void> main(List<String> args) => build(args, (input, output) async {
  if (!input.config.buildCodeAssets) return;
  final code = input.config.code;
  final os = code.targetOS;
  final arch = code.targetArchitecture;
  final goOS = {OS.linux: 'linux', OS.windows: 'windows', OS.android: 'android', OS.macOS: 'darwin', OS.iOS: 'ios'}[os];
  final goArch = {
    Architecture.arm64: 'arm64',
    Architecture.x64: 'amd64',
    Architecture.arm: 'arm',
    Architecture.ia32: '386',
  }[arch];
  if (goOS == null || goArch == null) return;
  final root = input.packageRoot.resolve('native/private_network/');
  for (final f in Directory.fromUri(root).listSync()) {
    if (f is File) output.dependencies.add(f.uri);
  }
  final file = File.fromUri(input.outputDirectory.resolve(os.dylibFileName('pleazyng_network')));
  final prebuilt =
      input.userDefines.path('private_network') ??
      (os == OS.linux && arch == Architecture.arm
          ? input.packageRoot.resolve('build/private-network/webos/libpleazyng_network.so')
          : null);
  if (prebuilt != null) {
    output.dependencies.add(prebuilt);
    await File.fromUri(prebuilt).copy(file.path);
    output.assets.code.add(
      CodeAsset(package: input.packageName, name: 'private_network', linkMode: DynamicLoadingBundled(), file: file.uri),
    );
    return;
  }
  final env = {'CGO_ENABLED': '1', 'GOOS': goOS, 'GOARCH': goArch};
  if (os == OS.android) {
    final triple = {'arm64': 'aarch64', 'amd64': 'x86_64', 'arm': 'armv7a', '386': 'i686'}[goArch]!;
    final target = '$triple-linux-android${goArch == "arm" ? "eabi" : ""}${code.android.targetNdkApi}';
    env['CC'] = '"${code.cCompiler!.compiler.toFilePath()}" --target=$target';
  } else if (os == OS.macOS) {
    const sdk = 'macosx';
    final path = await Process.run('xcrun', ['--sdk', sdk, '--show-sdk-path']);
    if (path.exitCode != 0) throw StateError('Missing Apple SDK $sdk');
    final min = '-mmacosx-version-min=${code.macOS.targetVersion}.0';
    final flags = '-arch ${goArch == "amd64" ? "x86_64" : "arm64"} -isysroot "${path.stdout.toString().trim()}" $min';
    env.addAll({'CC': 'clang', 'CGO_CFLAGS': flags, 'CGO_LDFLAGS': flags});
  } else if (os == OS.windows) {
    // Flutter runs the hook again after pub get. Select MinGW only for cgo,
    // keeping the default MSVC compiler for CMake and Flutter plugins.
    final armClang = goArch == 'arm64'
        ? (Platform.environment['PATH'] ?? '')
              .split(';')
              .where((dir) => dir.replaceAll('\\', '/').toLowerCase().endsWith('/clangarm64/bin'))
              .firstOrNull
        : null;
    env['CC'] =
        Platform.environment['CC'] ??
        (armClang != null
            ? '"${armClang.replaceAll('\\', '/')}/clang.exe"'
            : goArch == 'arm64'
            ? 'aarch64-w64-mingw32-gcc'
            : 'x86_64-w64-mingw32-gcc');
  } else if (code.cCompiler != null) {
    env['CC'] = code.cCompiler!.compiler.toFilePath();
  }
  final result = os == OS.iOS
      ? await Process.run('python3', [
          root.resolve('apple.py').toFilePath(),
          code.iOS.targetSdk.type,
          goArch == 'amd64' ? 'x86_64' : 'arm64',
          code.iOS.targetVersion.toString(),
          file.path,
        ])
      : await Process.run(
          'go',
          [
            'build',
            '-mod=readonly',
            '-tags=ts_omit_logtail',
            '-trimpath',
            '-ldflags=-s -w',
            '-buildmode=c-shared',
            '-o',
            file.path,
            '.',
          ],
          workingDirectory: root.toFilePath(),
          environment: env,
        );
  if (result.exitCode != 0) throw StateError('Private network build for $goOS/$goArch failed: ${result.stderr}');
  output.assets.code.add(
    CodeAsset(package: input.packageName, name: 'private_network', linkMode: DynamicLoadingBundled(), file: file.uri),
  );
});
