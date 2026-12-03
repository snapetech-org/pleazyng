#!/usr/bin/env ruby
# SPDX-License-Identifier: AGPL-3.0-only
require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require 'rbconfig'
require 'xcodeproj'

class RommExtensionConfigurationTest < Minitest::Test
  def test_production_worker_links_cpp_in_every_configuration_without_losing_flags
    Dir.mktmpdir('pleazyng-romm-config-') do |root|
      script_dir = File.join(root, 'scripts/games')
      FileUtils.mkdir_p([script_dir, File.join(root, 'ios/Flutter')])
      script = File.join(script_dir, 'configure_romm_extension.rb')
      FileUtils.cp(File.join(__dir__, 'configure_romm_extension.rb'), script)
      project_path = File.join(root, 'ios/Runner.xcodeproj')
      project = Xcodeproj::Project.new(project_path)
      host = project.new_target(:application, 'Runner', :ios, '15.5')
      host.add_build_configuration('Profile', :release)
      host.new_shell_script_build_phase('Flutter build')
      host.new_shell_script_build_phase('Thin Binary')
      host.new_shell_script_build_phase('[CP] Embed Pods Frameworks')
      host.new_shell_script_build_phase('[CP] Copy Pods Resources')
      worker = project.new_target(:app_extension, 'RommWorker', :ios, '26.0')
      worker.build_configurations.each do |config|
        config.build_settings['OTHER_LDFLAGS'] = '-Wl,-dead_strip'
      end
      project.save

      assert system(RbConfig.ruby, script, project_path)
      first = File.binread(File.join(project_path, 'project.pbxproj'))
      assert system(RbConfig.ruby, script, project_path)
      assert_equal first, File.binread(File.join(project_path, 'project.pbxproj'))
      project = Xcodeproj::Project.open(project_path)
      host = project.targets.find { |target| target.name == 'Runner' }
      order = host.build_phases.map(&:display_name)
      ['Thin Binary', '[CP] Embed Pods Frameworks', '[CP] Copy Pods Resources'].each do |name|
        assert_operator order.index('Embed Romm Extension'), :<, order.index(name), name
      end
      assert_operator order.index('Flutter build'), :<, order.index('Embed Romm Extension')
      worker = project.targets.find { |target| target.name == 'RommWorker' }
      assert_equal %w[Debug Profile Release], worker.build_configurations.map(&:name).sort
      worker.build_configurations.each do |config|
        flags = config.build_settings['OTHER_LDFLAGS']
        assert_equal 1, flags.count('-lc++'), config.name
        assert_includes flags, '$(inherited)', config.name
        assert_includes flags, '-Wl,-dead_strip', config.name unless config.name == 'Profile'
      end
    end
  end

  def test_store_removal_unlinks_host_broker_and_worker_target
    Dir.mktmpdir('pleazyng-romm-store-') do |root|
      script_dir = File.join(root, 'scripts/games')
      FileUtils.mkdir_p(script_dir)
      script = File.join(script_dir, 'remove_romm_extension.rb')
      FileUtils.cp(File.join(__dir__, 'remove_romm_extension.rb'), script)
      project_path = File.join(root, 'ios/Runner.xcodeproj')
      project = Xcodeproj::Project.new(project_path)
      host = project.new_target(:application, 'Runner', :ios, '15.5')
      worker = project.new_target(:app_extension, 'RommWorker', :ios, '26.0')
      group = project.main_group.find_subpath('RommWorker', true)
      host_broker = group.new_file('../../native/games/romm/apple/extension/HostBroker.swift')
      host.source_build_phase.add_file_reference(host_broker)
      host.add_dependency(worker)
      embed = host.new_copy_files_build_phase('Embed Romm Extension')
      embed.add_file_reference(worker.product_reference)
      project.save

      assert system(RbConfig.ruby, script, project_path)

      project = Xcodeproj::Project.open(project_path)
      host = project.targets.find { |target| target.name == 'Runner' }
      refute project.targets.any? { |target| target.name == 'RommWorker' }
      refute host.source_build_phase.files.any? { |build_file|
        File.basename(build_file.file_ref&.path.to_s) == 'HostBroker.swift'
      }
      assert_empty host.dependencies
      refute host.copy_files_build_phases.any? { |phase| phase.name == 'Embed Romm Extension' }
    end
  end
end
