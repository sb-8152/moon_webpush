// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
name = "sb-8152/moon_webpush"

version = "0.11.1"

readme = "README.md"

repository = "https://github.com/sb-8152/moon_webpush"

license = "MIT"

keywords = [ "webpush", "web-push", "push", "crypto" ]

preferred_target = "native"

description = "A Web Push sender library for MoonBit"

import {
  "moonbitstack/mooncrypt@0.5.4",
  "moonbitstack/moonseed@0.2.2",
}
