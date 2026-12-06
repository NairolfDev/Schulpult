#!/usr/bin/env ruby
# Adds the SwiftUI watchOS companion app (ios/UnitsWatch) to Runner.xcodeproj
# and embeds it in the iPhone app. Idempotent: does nothing if the target
# exists. Needs the xcodeproj gem (`gem install xcodeproj`).
#
#   ruby tool/ios/add_watch_target.rb
require 'xcodeproj'

ROOT = File.expand_path('../..', __dir__)
project = Xcodeproj::Project.open(File.join(ROOT, 'ios/Runner.xcodeproj'))

runner = project.targets.find { |t| t.name == 'Runner' } or abort 'Runner target missing'

# One bundle ID for everything, set in ios/Signing.xcconfig (free Apple IDs
# may have to change it).
# Project-level fallback (RunnerTests has no xcconfig).
project.build_configurations.each do |config|
  config.build_settings['UNITS_BUNDLE_ID'] ||= 'dev.nairolf.schulpult'
end
ids = { 'Runner' => '$(UNITS_BUNDLE_ID)', 'RunnerTests' => '$(UNITS_BUNDLE_ID).RunnerTests' }
project.targets.each do |target|
  next unless ids.key?(target.name)
  target.build_configurations.each do |config|
    config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = ids[target.name]
  end
end

if project.targets.any? { |t| t.name == 'UnitsWatch' }
  project.save
  puts 'UnitsWatch target already present (bundle IDs updated).'
  exit 0
end

watch = project.new_target(:application, 'UnitsWatch', :watchos, '10.0', nil, :swift)

group = project.main_group.find_subpath('UnitsWatch', true)
group.set_source_tree('<group>')
group.set_path('UnitsWatch')

sources = %w[UnitsWatchApp.swift ContentView.swift SessionStore.swift WatchPayload.swift Strings.swift]
sources.each { |f| watch.add_file_references([group.new_reference(f)]) }
watch.add_resources([group.new_reference('Assets.xcassets')])
group.new_reference('Info.plist')
xcconfig = group.new_reference('UnitsWatch.xcconfig')
project.main_group.new_reference('Signing.xcconfig') unless project.main_group.files.any? { |f| f.path == 'Signing.xcconfig' }

watch.build_configurations.each do |config|
  config.base_configuration_reference = xcconfig
  s = config.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = '$(UNITS_BUNDLE_ID).watchkitapp'
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['INFOPLIST_FILE'] = 'UnitsWatch/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'YES'
  s['INFOPLIST_KEY_CFBundleDisplayName'] = 'Schulpult'
  s['INFOPLIST_KEY_WKCompanionAppBundleIdentifier'] = '$(UNITS_BUNDLE_ID)'
  s['INFOPLIST_KEY_UISupportedInterfaceOrientations'] =
    'UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown'
  s['SDKROOT'] = 'watchos'
  s['SUPPORTED_PLATFORMS'] = 'watchos watchsimulator'
  s['WATCHOS_DEPLOYMENT_TARGET'] = '10.0'
  s['TARGETED_DEVICE_FAMILY'] = '4'
  s['SKIP_INSTALL'] = 'YES'
  s['SWIFT_VERSION'] = '5.0'
  s['SWIFT_EMIT_LOC_STRINGS'] = 'YES'
  s['ENABLE_PREVIEWS'] = 'YES'
  s['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
  s['ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME'] = 'AccentColor'
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks']
  s.delete('IPHONEOS_DEPLOYMENT_TARGET')
  s.delete('ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES')
end

# Swift links Foundation by itself; the gem's reference would pin one SDK
# version (e.g. WatchOS26.0.sdk) and break with other Xcode versions.
watch.frameworks_build_phase.files.to_a.each do |file|
  ref = file.file_ref
  file.remove_from_project
  ref&.remove_from_project
end
frameworks_group = project.frameworks_group
frameworks_group.groups.select { |g| g.children.empty? }.each(&:remove_from_project)

# Runner builds the watch app first and copies it to Schulpult.app/Watch.
runner.add_dependency(watch)
embed = project.new(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
embed.name = 'Embed Watch Content'
embed.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
embed.dst_subfolder_spec = '16' # products directory
build_file = embed.add_file_reference(watch.product_reference, true)
build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
# Before Flutter's "Thin Binary" script, otherwise Xcode reports a cycle.
thin = runner.build_phases.index { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
if thin
  runner.build_phases.insert(thin, embed)
else
  runner.build_phases << embed
end

project.save
puts 'Added UnitsWatch target ($(UNITS_BUNDLE_ID).watchkitapp) and embedded it in Runner.'
