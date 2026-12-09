# Select the prepared iOS plugin without modifying Flutter's package metadata,
# its pub cache, or another platform's dependency graph. Compose with the store
# profile's existing Flutter plugin-list hook.
def pleazyng_use_prepared_sherpa_plugin(path)
  return if path.empty?
  unless File.file?(File.join(path, 'ios', 'sherpa_onnx_ios.podspec'))
    raise 'The prepared iOS Sherpa plugin is missing its Podspec'
  end

  original_plugin_list = method(:flutter_get_plugins_list)
  define_singleton_method(:flutter_get_plugins_list) do |dependencies_hash, platform|
    plugins = original_plugin_list.call(dependencies_hash, platform)
    next plugins unless platform == 'ios'

    plugins.map do |plugin|
      plugin['name'] == 'sherpa_onnx_ios' ? plugin.merge('path' => path) : plugin
    end
  end
end
