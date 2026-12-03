#!/usr/bin/env ruby
# Remove the optional ROM worker target from an Apple App Store archive project.
require 'xcodeproj'

root = File.expand_path('../..', __dir__)
project_path = ARGV[0] || File.join(root, 'ios/Runner.xcodeproj')
project = Xcodeproj::Project.open(project_path)
worker = project.targets.find { |target| target.name == 'RommWorker' }
if worker
  host = project.targets.find { |target| target.name == 'Runner' }
  if host
    host.dependencies.reject! { |dependency| dependency.target == worker }
    host.copy_files_build_phases.select { |phase| phase.name == 'Embed Romm Extension' }.each do |phase|
      host.build_phases.delete(phase)
    end
  end
  project.targets.delete(worker)
  attributes = project.root_object.attributes['TargetAttributes']
  attributes.delete(worker.uuid) if attributes
end

# HostBroker.swift is added to Runner when the developer RomM extension is
# configured. Removing only the extension target leaves this host source in
# the Store archive and its unresolved plezy_retro_apple_initialize reference
# makes the otherwise restricted iOS app fail at link time.
host = project.targets.find { |target| target.name == 'Runner' }
if host
  host.source_build_phase.files.each do |build_file|
    path = build_file.file_ref&.path
    host.source_build_phase.files.delete(build_file) if File.basename(path.to_s) == 'HostBroker.swift'
  end
end

project.main_group.groups.select { |group| group.name == 'RommWorker' }.each do |group|
  project.main_group.children.delete(group)
end
project.save
puts 'Removed ROM/emulator worker target from the iOS App Store archive project.'
