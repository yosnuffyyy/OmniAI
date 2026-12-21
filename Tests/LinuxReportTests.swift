import Foundation
import Testing

@testable import OmniCore

@Test func linuxReportLimits() throws {
  let valid = try #require(LinuxReport(Data("[100,90,50000,4126,6300]".utf8)))
  #expect(valid.recovery == 90)
  #expect(valid.boot == 100)
  for invalid in [
    "[]", "[0,1,2,4126,4]", "[10,1,2,28,4]", "[1,2,3,4126,65537]", "[60001,2,3,4126,1]",
    "[1,1,3,4126,4,5]", "[1,1,3,4127,3]", "[1,2,3,4126,-1]",
  ] {
    #expect(LinuxReport(Data(invalid.utf8)) == nil)
  }
}
