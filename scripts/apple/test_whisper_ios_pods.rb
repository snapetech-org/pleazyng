require 'json'
require 'ostruct'
require_relative 'whisper_ios_pods'

class TestWhisperTarget
  attr_reader :name, :build_configurations, :shell_script_build_phases
  def initialize(name)
    @name = name
    @build_configurations = %w[Debug Profile Release].map do |configuration|
      OpenStruct.new(name: configuration, build_settings: { 'EXISTING' => 'preserved' })
    end
    @shell_script_build_phases = []
  end
  def new_shell_script_build_phase(name)
    phase = OpenStruct.new(name: name)
    @shell_script_build_phases << phase
    phase
  end
end

module Open3
  def self.capture3(*arguments)
    raise 'Wrong source verifier invocation' unless arguments.last == '--prepare'
    [JSON.generate({ 'package_root' => '/verified/package' }), '', OpenStruct.new(success?: true)]
  end
end

root = ARGV.fetch(0)
target = TestWhisperTarget.new('flutter_whisper_ggml')
other = TestWhisperTarget.new('OtherPlugin')
installer = OpenStruct.new(pods_project: OpenStruct.new(targets: [target, other]))
pleazyng_configure_whisper_exports(installer, File.join(root, 'ios'), nil)
raise 'Source-only inspection was changed' unless target.shell_script_build_phases.empty?
2.times { pleazyng_configure_whisper_exports(installer, File.join(root, 'ios'), {}) }
raise 'Duplicate post-link guard' unless target.shell_script_build_phases.length == 1
target.build_configurations.each do |config|
  next if config.name == 'Release'
  raise 'Non-Release configuration changed' unless config.build_settings == { 'EXISTING' => 'preserved' }
end
raise 'Another framework was changed' unless other.build_configurations.all? { |config| config.build_settings == { 'EXISTING' => 'preserved' } }
settings = target.build_configurations.last.build_settings
raise 'Simulator or Debug export setting' if settings.key?('EXPORTED_SYMBOLS_FILE')
raise 'Missing source-link export setting' unless settings['EXPORTED_SYMBOLS_FILE[sdk=iphoneos*]'] == File.join(root, 'scripts/apple/Whisper.exports')
raise 'Missing source-link dead stripping' unless settings['DEAD_CODE_STRIPPING[sdk=iphoneos*]'] == 'YES'
phase = target.shell_script_build_phases.first
raise 'No real linked binary dependency' unless phase.input_paths.include?('$(TARGET_BUILD_DIR)/$(EXECUTABLE_PATH)')
raise 'No incremental input check' unless phase.always_out_of_date == '1' && phase.shell_script.include?('--xcode-verify')
raise 'Inactive target invokes guard' unless phase.shell_script.include?('Release:iphoneos)') && phase.shell_script.include?('*) exit 0 ;; '.strip)
puts JSON.generate({ 'release_device_only' => true, 'guard_phases' => target.shell_script_build_phases.length })
