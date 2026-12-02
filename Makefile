# Build ComboOnly.dylib cho iOS arm64 (can macOS + Xcode + xxd)
SDK    := $(shell xcrun --sdk iphoneos --show-sdk-path)
CLANG  := xcrun -sdk iphoneos clang
CFLAGS = -dynamiclib -arch arm64 -miphoneos-version-min=12.0 -isysroot $(SDK) -O2 -fobjc-arc -Wno-deprecated-declarations

.PHONY: all clean
all: ComboOnly.dylib

payload_js.h: payload.js
	xxd -i payload.js > payload_js.h

ComboOnly.dylib: ComboOnly.m payload_js.h
	$(CLANG) $(CFLAGS) -o $@ ComboOnly.m -framework Foundation -framework UIKit
	ldid -S $@ 2>/dev/null || codesign -fs - $@

clean:
	rm -f ComboOnly.dylib payload_js.h
