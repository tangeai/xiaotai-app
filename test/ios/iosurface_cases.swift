// Synthetic buffers only. Compiled with the plugin helper by check_iosurface.sh.
private func verify(_ format: OSType, surface: Bool) {
  let w = 318, h = 178
  var attrs: [String: Any] = [kCVPixelBufferBytesPerRowAlignmentKey as String: 512]
  if surface { attrs[kCVPixelBufferIOSurfacePropertiesKey as String] = [:] }
  var buffer: CVPixelBuffer?
  precondition(CVPixelBufferCreate(nil, w, h, format, attrs as CFDictionary, &buffer) == 0)
  let src = buffer!
  precondition((CVPixelBufferGetIOSurface(src) != nil) == surface)
  CVBufferSetAttachment(src, kCVImageBufferColorPrimariesKey,
                        kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
  let planes = CVPixelBufferGetPlaneCount(src)
  func checkBytes(_ frame: CVPixelBuffer, fill: Bool) {
    let flags: CVPixelBufferLockFlags = fill ? [] : .readOnly
    precondition(CVPixelBufferLockBaseAddress(frame, flags) == 0)
    defer { CVPixelBufferUnlockBaseAddress(frame, flags) }
    for i in 0..<max(1, planes) {
      let base = planes == 0 ? CVPixelBufferGetBaseAddress(frame)! : CVPixelBufferGetBaseAddressOfPlane(frame, i)!
      let stride = planes == 0 ? CVPixelBufferGetBytesPerRow(frame) : CVPixelBufferGetBytesPerRowOfPlane(frame, i)
      let rows = i == 0 ? h : h / 2
      let bytes = planes == 0 ? w * 4 : w
      precondition(stride >= bytes)
      for y in 0..<rows {
        let row = base.advanced(by: y * stride).assumingMemoryBound(to: UInt8.self)
        for x in 0..<bytes {
          let expected = UInt8(truncatingIfNeeded: x + 7 * y + 23 * i)
          if fill { row[x] = expected } else { precondition(row[x] == expected) }
        }
      }
    }
  }
  checkBytes(src, fill: true)
  let dst = simulatorTextureBuffer(src)
  precondition((dst === src) == surface)
  precondition(CVPixelBufferGetIOSurface(dst) != nil)
  precondition(CVPixelBufferGetPixelFormatType(dst) == format)
  precondition(CVPixelBufferGetWidth(dst) == w && CVPixelBufferGetHeight(dst) == h)
  precondition(CVPixelBufferGetPlaneCount(dst) == planes)
  precondition(simulatorTextureBuffer(dst) === dst)
  let primaries = CVBufferCopyAttachment(dst, kCVImageBufferColorPrimariesKey, nil)
  precondition(CFEqual(primaries, kCVImageBufferColorPrimaries_ITU_R_709_2))
  checkBytes(dst, fill: false)
}
for format in [kCVPixelFormatType_32BGRA, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
               kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange] {
  for surface in [false, true] { verify(format, surface: surface) }
}
print("PASS: 6 CoreVideo cases")
