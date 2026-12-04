# Adds the home-screen widget and the Search control (5.100.0, ADR-293; F-215)
# to ios/Runner.xcodeproj. Once: see "Once only" below.
#
#   (cd ios && ruby ../tool/add_widget_target.rb && pod install)
#
# The extension (`ios/Widget`, bundle xp.NoteLetter.Flutter.Widget) shares the
# App Group and the keychain group the share extension shares with Runner
# (F-122), so it reads the letter as whoever signed in to the app. Its tokens,
# faces and emulator handoff are the share extension's own files, compiled in
# again rather than copied: one Theme.swift is gated (5l), and a copy would be
# one more palette to drift.
require 'xcodeproj'

PROJECT = 'Runner.xcodeproj'
TEAM    = '3SA8A2JP3T'
NAME    = 'Widget'
BUNDLE  = 'xp.NoteLetter.Flutter.Widget'
# WidgetKit's `containerBackground` is iOS 17; the Search control asks for 18
# at the call. On an older iOS the app runs and the gallery has no widget.
EXT_DEPLOY = '17.0'
SHARED = %w[Theme.swift Typography.swift FontLoader.swift EmulatorConfig.swift Spacing.swift]

project = Xcodeproj::Project.open(PROJECT)
runner  = project.targets.find { |t| t.name == 'Runner' }
raise 'no Runner target' unless runner
share_group = project.main_group['Share']
raise 'no Share group (run tool/add_share_target.rb first)' unless share_group

# ── Once only ─────────────────────────────────────────────────────────────────
# As add_share_target.rb: removing a target leaves orphans, so to change what
# this adds, restore the project file from git and run it again.
if project.targets.any? { |t| t.name == NAME }
  abort "#{NAME} is already in #{PROJECT}. To re-add it: git checkout ios/#{PROJECT}/project.pbxproj, then run this and `pod install` again."
end

# ── The extension target ─────────────────────────────────────────────────────
ext = project.new_target(:app_extension, NAME, :ios, EXT_DEPLOY)
group = project.main_group.new_group(NAME, NAME)
Dir.children(NAME).sort.each do |f|
  ref = group.new_reference(f)
  ext.add_file_references([ref]) if f.end_with?('.swift')
end
SHARED.each do |f|
  ref = share_group.files.find { |r| r.path == f }
  raise "no Share/#{f}" unless ref
  ext.add_file_references([ref])
end

fonts_group = group.new_group('Fonts', '../../assets/fonts')
%w[SourceSerif4-Variable.ttf SourceSerif4-Italic-Variable.ttf
   Geist-Regular.ttf Geist-Medium.ttf Geist-SemiBold.ttf
   GeistMono-Regular.ttf GeistMono-Medium.ttf].each do |f|
  raise "missing font #{f}" unless File.exist?(File.join('..', 'assets', 'fonts', f))
  ext.add_resources([fonts_group.new_reference(f)])
end
plist = project.files.find { |r| File.basename(r.path.to_s) == 'GoogleService-Info.plist' }
raise 'no Runner/GoogleService-Info.plist' unless plist
ext.add_resources([plist])

flutter_group = project.main_group['Flutter']
xc = %w[Debug Release Profile].to_h do |n|
  ref = flutter_group.new_reference("Flutter/Widget#{n}.xcconfig")
  ref.name = "Widget#{n}.xcconfig"
  raise "missing ios/Flutter/Widget#{n}.xcconfig" unless ref.real_path.file?
  [n, ref]
end
unless ext.build_configurations.any? { |c| c.name == 'Profile' }
  release = ext.build_configurations.find { |c| c.name == 'Release' }
  profile = ext.add_build_configuration('Profile', :release)
  profile.build_settings.merge!(release.build_settings)
end

ext.build_configurations.each do |c|
  c.base_configuration_reference = xc[c.name]
  c.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER'      => BUNDLE,
    'PRODUCT_NAME'                   => '$(TARGET_NAME)',
    'INFOPLIST_FILE'                 => "#{NAME}/Info.plist",
    'GENERATE_INFOPLIST_FILE'        => 'NO',
    'CODE_SIGN_ENTITLEMENTS'         => "#{NAME}/Widget.entitlements",
    'CODE_SIGN_STYLE'                => 'Automatic',
    'DEVELOPMENT_TEAM'               => TEAM,
    'SWIFT_VERSION'                  => '5.0',
    'IPHONEOS_DEPLOYMENT_TARGET'     => EXT_DEPLOY,
    'TARGETED_DEVICE_FAMILY'         => '1,2',
    'SKIP_INSTALL'                   => 'YES',
    'APPLICATION_EXTENSION_API_ONLY' => 'YES',
    'LD_RUNPATH_SEARCH_PATHS'        => ['$(inherited)', '@executable_path/Frameworks',
                                         '@executable_path/../../Frameworks'],
    'SWIFT_ACTIVE_COMPILATION_CONDITIONS' => c.name == 'Debug' ? 'DEBUG' : '',
  )
end

# ── Embed it in Runner, in the share extension's phase ──────────────────────
runner.add_dependency(ext)
embed = runner.build_phases.find { |p| p.display_name == 'Embed Foundation Extensions' }
raise 'no Embed Foundation Extensions phase (run tool/add_share_target.rb first)' unless embed
bf = embed.add_file_reference(ext.product_reference)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

# ── Tests ────────────────────────────────────────────────────────────────────
# The featured rule, the REST decoding and the links, in the unit bundle:
# LetterRead.swift compiled in from ios/Widget, so what the tests hold is the
# widget's own reader.
# And its views, drawn at each size and theme (WidgetFramesTests): nothing puts
# a widget on a simulator's home screen, so this is how the widget is seen.
unit_tests = project.targets.find { |t| t.name == 'RunnerTests' }
tests_group = project.main_group['RunnerTests']
%w[WidgetLetterReadTests.swift WidgetFramesTests.swift].each do |f|
  unit_tests.add_file_references([tests_group.new_reference(f)])
end
%w[LetterRead.swift LetterWidgetViews.swift].each do |f|
  unit_tests.add_file_references([group.files.find { |r| r.path == f }])
end
%w[Theme.swift Typography.swift Spacing.swift].each do |f|
  unit_tests.add_file_references([share_group.files.find { |r| r.path == f }])
end
# The links as iOS delivers them (WidgetLinkTests): the UI-test runner opens
# each noteletter://app URL through the system and presses Open.
ui_tests = project.targets.find { |t| t.name == 'RunnerUITests' }
ui_tests.add_file_references([project.main_group['RunnerUITests'].new_reference('WidgetLinkTests.swift')])
# Those are the extensions' own sources (Share is iOS 16, the widget 17), so the
# unit bundle is built at the widget's floor. It is hosted by Runner on the
# simulator; nothing ships it, and the app's own floor does not move.
unit_tests.build_configurations.each do |c|
  c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = EXT_DEPLOY
end

project.save
puts "targets: #{project.targets.map(&:name).join(', ')}"
puts "Runner phases: #{runner.build_phases.map(&:display_name).join(' | ')}"
