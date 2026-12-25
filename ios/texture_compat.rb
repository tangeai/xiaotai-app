require 'digest'

# Compile an isolated copy. Flutter symlinks the original into the pub cache.
def prepare_texture_source(target)
  refs = target.source_build_phase.files_references.select { |ref| ref.path.end_with?('TiRtcPlugin.swift') }
  raise 'Expected one TiRtcPlugin.swift' unless refs.size == 1

  ref = refs.first
  source = File.read(ref.real_path)
  unless Digest::SHA256.hexdigest(source) == '14000412c80b9ab22b5c8ec9d222af19891c146e9dfe2bf43a50646588e9ef22'
    raise 'Review TiRTC 2.5.0 texture compatibility before upgrading'
  end

  # Drop upstream simulator debug sampling, including its method channel.
  source.gsub!(/^ *#if targetEnvironment\(simulator\) && DEBUG\n.*?^ *#endif\n/m, '')
  source.sub!('let nextPixelBuffer = rawPixelBuffer.map', 'let incoming = rawPixelBuffer.map')
  helper = File.read(File.join(__dir__, 'SimulatorTexture.swift'))
  source.sub!(/let incoming = rawPixelBuffer\.map \{[^}]+\}/) do |binding|
    <<~SWIFT
      #{binding}
      #if targetEnvironment(simulator)
      let nextPixelBuffer = incoming.map(simulatorTextureBuffer)
      #else
      let nextPixelBuffer = incoming
      #endif
    SWIFT
  end
  source << "\n#if targetEnvironment(simulator)\n#{helper}\n#endif\n"
  unless source.include?("incoming.map(simulatorTextureBuffer)") && !source.include?("sampleBrightness")
    raise "TiRTC simulator adaptation failed"
  end
  output = target.project.path.dirname.join('TiRtcPlugin.swift')
  File.write(output, source)
  ref.set_source_tree('SOURCE_ROOT')
  ref.path = output.basename.to_s
end
