// error: extension declares a conformance of imported type 'Class' to imported protocol 'ExpressibleByStringInterpolation'; the owners of 'TypedHTML' have marked this conformance as unavailable
// names no fix: the last error of its line gives the library's, a Class is a whole literal; @retroactive takes this first error away and leaves that one
import TypedHTML

extension Class: ExpressibleByStringInterpolation {}
