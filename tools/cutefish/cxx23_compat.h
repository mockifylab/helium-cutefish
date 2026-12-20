// Stand-in for the C++23 library names that Chromium 159's headers use and the
// sandbox's GCC 13 libstdc++ does not have (std::from_range; std::ranges::fold_left
// is there).  Force-included by
// tools/syntax_check.py only; never shipped and never part of a build.
//
// Adding names to namespace std is undefined behaviour in general, which is
// another reason this lives in the checking tooling rather than in the fork.
// Without it the errors are in //base headers, three steps away from the code
// under test, and they hide everything past them.

#ifndef TOOLS_SYNTAX_CHECK_CXX23_COMPAT_H_
#define TOOLS_SYNTAX_CHECK_CXX23_COMPAT_H_

#include <cstddef>
#include <utility>

#ifndef __cpp_lib_from_range
namespace std {
struct from_range_t {
  explicit from_range_t() = default;
};
inline constexpr from_range_t from_range{};
}  // namespace std
#endif  // __cpp_lib_from_range


#endif  // TOOLS_SYNTAX_CHECK_CXX23_COMPAT_H_
