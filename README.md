# ComboOnly.dylib (iOS arm64)
Chi con 2 thu: cong tac bat/tat khoa combo + o nhap gia tri combo (0 - 9999999).
Nut tron "C" tren man hinh: cham de mo/dong bang, giu va keo de di chuyen.
Cai dat duoc luu lai (NSUserDefaults), lan sau mo game tu nho.

## Build (macOS + Xcode)
    make            # ra ComboOnly.dylib

## Inject vao IPA (khong jailbreak)
    pip install insert_dylib   # hoac brew install optool
    # Cach de nhat: Sideloadly > Advanced Options > Inject dylib > chon ComboOnly.dylib

## Debug
Console.app, loc "ComboOnly". Thay "symbols OK" la da tim duoc engine.
Neu khong thay: nm -g <binary game> | grep ScriptEngine  (game strip symbol -> can hook theo offset)
