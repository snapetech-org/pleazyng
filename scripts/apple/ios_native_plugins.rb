require 'json'

# Compose with the existing Store/torrent and prepared-Sherpa hooks. Flutter's
# Dart plugin metadata is preserved for the other target platforms.
def pleazyng_select_ios_plugins(ios_directory)
  root = File.expand_path('..', ios_directory)
  profile_path = File.join(root, 'build', 'ios-native-plugins', 'profile.json')
  unless system('python3', File.join(root, 'scripts', 'apple', 'select_ios_plugins.py'),
                '--source-root', root, '--prepare', profile_path)
    raise 'Could not prepare the scoped iOS native plugins'
  end
  profile = JSON.parse(File.read(profile_path))
  return nil if profile.nil? # Preserve CodeQL's unresolved source-only checkout.
  original_plugin_list = method(:flutter_get_plugins_list)
  define_singleton_method(:flutter_get_plugins_list) do |dependencies_hash, platform|
    plugins = original_plugin_list.call(dependencies_hash, platform)
    next plugins unless platform == 'ios'

    plugins.reject { |plugin| profile['excluded_plugins'].include?(plugin['name']) }.map do |plugin|
      path = profile['prepared_plugins'][plugin['name']]
      path ? plugin.merge('path' => path) : plugin
    end
  end
  profile
end

def pleazyng_record_ios_plugin_profile(installer, profile)
  return if profile.nil?

  File.write(File.join(installer.sandbox.root, 'pleazyng-native-plugins.json'),
             JSON.pretty_generate(profile) + "\n")
end
