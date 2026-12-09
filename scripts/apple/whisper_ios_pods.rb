require 'json'
require 'open3'

# Upstream stays in the shared pub cache without source/podspec mutations. This
# setting affects the source linker of exactly one Release iPhoneOS pod target.
def pleazyng_configure_whisper_exports(installer, ios_directory, native_profile)
  return if native_profile.nil? # Preserve the unresolved CodeQL source checkout.

  root = File.expand_path('..', ios_directory)
  script = File.join(root, 'scripts/apple/whisper_ios_exports.py')
  stdout, stderr, status = Open3.capture3('python3', script, '--source-root', root, '--prepare')
  raise "Could not verify pinned Whisper sources: #{stderr}" unless status.success?

  identity = JSON.parse(stdout)
  package = identity.fetch('package_root')
  targets = installer.pods_project.targets.select { |target| target.name == 'flutter_whisper_ggml' }
  raise 'Expected exactly one source-built iOS Whisper pod target' unless targets.length == 1

  target = targets.first
  release = target.build_configurations.select { |config| config.name == 'Release' }
  raise 'Expected one Release configuration for iOS Whisper' unless release.length == 1

  settings = release.first.build_settings
  export_file = File.join(root, 'scripts/apple/Whisper.exports')
  settings['EXPORTED_SYMBOLS_FILE[sdk=iphoneos*]'] = export_file
  settings['DEAD_CODE_STRIPPING[sdk=iphoneos*]'] = 'YES'

  name = 'Verify complete Whisper bridge'
  phase = target.shell_script_build_phases.find { |candidate| candidate.name == name }
  phase ||= target.new_shell_script_build_phase(name)
  phase.shell_path = '/bin/bash'
  phase.always_out_of_date = '1'
  phase.input_paths = [
    '$(TARGET_BUILD_DIR)/$(EXECUTABLE_PATH)',
    File.join(root, '.dart_tool/package_config.json'), File.join(root, 'pubspec.lock'),
    File.join(root, 'scripts/apple/whisper_ios_exports.py'),
    File.join(root, 'scripts/apple/whisper-ios-exports.lock.json'), export_file,
    File.join(root, 'scripts/apple/macho_size.py'),
    File.join(root, 'tools/dv-engine/apple_runtime_abi.py'),
    *%w[lib ios/Runner shared/apple native].map { |path| File.join(root, path) },
    *%w[ios lib whisper/v1.9.2 windows pubspec.yaml LICENSE].map { |path| File.join(package, path) }
  ]
  phase.output_paths = ['$(DERIVED_FILE_DIR)/pleazyng-whisper-exports.json']
  phase.shell_script = <<~'SH'
    set -euo pipefail
    case "${CONFIGURATION}:${PLATFORM_NAME}" in
      Release:iphoneos) ;;
      *) exit 0 ;;
    esac
    export PYTHONDONTWRITEBYTECODE=1
    python3 "${PODS_ROOT}/../../scripts/apple/whisper_ios_exports.py" \
      --source-root "${PODS_ROOT}/../.." --xcode-verify \
      --report "${DERIVED_FILE_DIR}/pleazyng-whisper-exports.json"
  SH
end
