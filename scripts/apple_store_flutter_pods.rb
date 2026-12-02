# CocoaPods discovers FFI packages from Flutter's plugin manifest even when the
# App Store profile compiles every call site out. Keep the full plugin manifest
# intact for developer builds and filter only the Store install's iOS/macOS pod
# list, so no BitTorrent native framework is linked into the Store app.
def pleazyng_exclude_store_torrent_plugin
  return unless ENV['APPLE_STORE_RESTRICTED'] == '1'

  flutter_plugin_list = method(:flutter_get_plugins_list)
  define_singleton_method(:flutter_get_plugins_list) do |dependencies_hash, platform|
    plugins = flutter_plugin_list.call(dependencies_hash, platform)
    if %w[ios macos].include?(platform)
      plugins.reject { |plugin| plugin['name'] == 'plezy_torrent' }
    else
      plugins
    end
  end
end
