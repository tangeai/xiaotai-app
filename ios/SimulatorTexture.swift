// The simulator's Metal texture cache cannot import CPU-only buffers.
// Leave IOSurface buffers and formats Flutter does not accept untouched.
private func simulatorTextureBuffer(_ src: CVPixelBuffer) -> CVPixelBuffer {
  guard CVPixelBufferGetIOSurface(src) == nil else { return src }
  let format = CVPixelBufferGetPixelFormatType(src)
  guard format == kCVPixelFormatType_32BGRA ||
    format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange ||
    format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange else { return src }
  let w = CVPixelBufferGetWidth(src), h = CVPixelBufferGetHeight(src)
  let attrs: [String: Any] = [
    kCVPixelBufferIOSurfacePropertiesKey as String: [:],
    kCVPixelBufferMetalCompatibilityKey as String: true,
  ]
  var copy: CVPixelBuffer?
  guard CVPixelBufferCreate(nil, w, h, format, attrs as CFDictionary, &copy) == kCVReturnSuccess,
    let dst = copy, CVPixelBufferGetIOSurface(dst) != nil,
    CVPixelBufferLockBaseAddress(src, .readOnly) == kCVReturnSuccess else { return src }
  defer { CVPixelBufferUnlockBaseAddress(src, .readOnly) }
  guard CVPixelBufferLockBaseAddress(dst, []) == kCVReturnSuccess else { return src }
  defer { CVPixelBufferUnlockBaseAddress(dst, []) }
  let planes = CVPixelBufferGetPlaneCount(src)
  guard planes == CVPixelBufferGetPlaneCount(dst) else { return src }
  for i in 0..<max(1, planes) {
    guard let from = planes == 0 ? CVPixelBufferGetBaseAddress(src) : CVPixelBufferGetBaseAddressOfPlane(src, i),
      let to = planes == 0 ? CVPixelBufferGetBaseAddress(dst) : CVPixelBufferGetBaseAddressOfPlane(dst, i)
    else { return src }
    let rows = planes == 0 ? h : CVPixelBufferGetHeightOfPlane(src, i)
    let bytes = planes == 0 ? w * 4 : CVPixelBufferGetWidthOfPlane(src, i) * (i == 0 ? 1 : 2)
    let a = planes == 0 ? CVPixelBufferGetBytesPerRow(src) : CVPixelBufferGetBytesPerRowOfPlane(src, i)
    let b = planes == 0 ? CVPixelBufferGetBytesPerRow(dst) : CVPixelBufferGetBytesPerRowOfPlane(dst, i)
    guard bytes <= min(a, b) else { return src }
    for y in 0..<rows { memcpy(to.advanced(by: y*b), from.advanced(by: y*a), bytes) }
  }
  CVBufferPropagateAttachments(src, dst)
  return dst
}
