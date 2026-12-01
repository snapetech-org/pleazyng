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

project.main_group.groups.select { |group| group.name == 'RommWorker' }.each do |group|
  project.main_group.children.delete(group)
end
project.save
puts 'Removed ROM/emulator worker target from the iOS App Store archive project.'
