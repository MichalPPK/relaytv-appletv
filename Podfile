use_frameworks!

# VLC's player: plays the MPEG-TS, HLS, MKV and AVI streams TV providers send, which Apple's own player often cannot.
# LGPL 2.1: used unmodified as a separate framework; the licence is shown in the app under About.

target 'PRXRelayTV' do
  platform :tvos, '17.0'
  pod 'TVVLCKit', '~> 3.6'
end

target 'PRXRelayMobile' do
  platform :ios, '17.0'
  pod 'MobileVLCKit', '~> 3.6'

  target 'PRXRelayTests' do
    inherit! :search_paths
  end
end

target 'PRXRelayMac' do
  platform :osx, '14.0'
  pod 'VLCKit', '~> 3.6'
end

post_install do |installer|
  # Each app keeps our signing settings on top of the ones CocoaPods adds.
  installer.aggregate_targets.each do |agg|
    agg.xcconfigs.each_key do |name|
      path = agg.xcconfig_path(name)
      line = "#include \"../../../Config/Signing.xcconfig\"\n"
      text = File.read(path)
      File.write(path, line + text) unless text.start_with?(line)
    end
  end
  installer.pods_project.targets.each do |t|
    t.build_configurations.each do |c|
      c.build_settings['TVOS_DEPLOYMENT_TARGET'] = '17.0'
      c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
      c.build_settings['MACOSX_DEPLOYMENT_TARGET'] = '14.0'
    end
  end
end
