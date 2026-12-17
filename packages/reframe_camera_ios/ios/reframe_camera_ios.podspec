Pod::Spec.new do |s|
  s.name             = 'reframe_camera_ios'
  s.version          = '0.0.1'
  s.summary          = 'AVFoundation implementation of reframe_camera.'
  s.homepage         = 'https://github.com/reframe/reframe_camera'
  s.license          = { :type => 'Apache-2.0' }
  s.author           = 'ReFrame contributors'
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*.{swift,h,cpp}'
  s.public_header_files = 'Classes/core/*.h'
  s.resource_bundles = { 'reframe_camera_ios_privacy' => ['Resources/PrivacyInfo.xcprivacy'] }
  s.library          = 'c++'
  # Fetched by scripts/fetch_opencv.sh ios; not committed.
  s.vendored_frameworks = 'Frameworks/opencv2.framework'
  s.frameworks       = 'Accelerate', 'AVFoundation', 'CoreGraphics', 'CoreImage', 'CoreMedia',
                       'CoreMotion', 'CoreVideo', 'ImageIO', 'QuartzCore', 'UIKit'
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386'
  }
end
