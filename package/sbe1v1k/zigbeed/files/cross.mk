# SPDX-License-Identifier: GPL-2.0-only
# Loaded after the generated project. The SDK performs some initialization
# inside assertions, so keep them even when optimizing for size.
C_FLAGS := $(filter-out -O0 -Werror,$(C_FLAGS)) $(ZB_CPPFLAGS) $(ZB_CFLAGS) -fPIC -UNDEBUG
CXX_FLAGS := $(filter-out -O0 -Werror,$(CXX_FLAGS)) $(ZB_CPPFLAGS) $(ZB_CXXFLAGS) -fPIC -UNDEBUG
LD_FLAGS += $(ZB_LDFLAGS) -no-pie
