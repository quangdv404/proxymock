import Foundation
import Darwin

var buffer = [UnsafeMutableRawPointer?](repeating: nil, count: 128)
let count = backtrace(&buffer, Int32(buffer.count))
backtrace_symbols_fd(&buffer, count, STDOUT_FILENO)
