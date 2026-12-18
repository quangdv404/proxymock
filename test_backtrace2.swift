import Foundation
import Darwin

typealias P = UnsafeMutableRawPointer?
var frames: (P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P,P) = 
    (nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,
     nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil)

withUnsafeMutablePointer(to: &frames) { ptr in
    ptr.withMemoryRebound(to: UnsafeMutableRawPointer?.self, capacity: 32) { buffer in
        let count = backtrace(buffer, 32)
        backtrace_symbols_fd(buffer, count, STDOUT_FILENO)
    }
}
