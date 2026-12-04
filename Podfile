use_frameworks!

# VLC's player: plays the MPEG-TS, HLS, MKV and AVI streams IPTV providers send, which Apple's own player often cannot.

target 'PRXRelayTV' do
  platform :tvos, '17.0'
  pod 'TVVLCKit', '~> 3.6'

  target 'PRXRelayTVTests' do
    inherit! :search_paths
  end
end

target 'PRXRelayPad' do
  platform :ios, '17.0'
  pod 'MobileVLCKit', '~> 3.6'
end

post_install do |installer|
  installer.pods_project.targets.each do |t|
    t.build_configurations.each do |c|
      c.build_settings['TVOS_DEPLOYMENT_TARGET'] = '17.0'
      c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
    end
  end
end
