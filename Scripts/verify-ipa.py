import hashlib
import pathlib
import plistlib
import struct
import sys
import zipfile


path = pathlib.Path(sys.argv[1])
expected = path.with_suffix(".ipa.sha256").read_text().split()[0]
assert hashlib.sha256(path.read_bytes()).hexdigest() == expected
with zipfile.ZipFile(path) as package:
    assert package.testzip() is None
    app = "Payload/Mochy.app/"
    info = plistlib.loads(package.read(app + "Info.plist"))
    assert info["CFBundleDisplayName"] == "Music X", info
    assert info["CFBundleIdentifier"] == "com.mochyy.mochyios", info
    assert info["MinimumOSVersion"] == "17.0", info
    assert info["UIDeviceFamily"] == [1], info
    assert "audio" in info["UIBackgroundModes"], info
    assert app + "Assets.car" in package.namelist()
    assert app + "embedded.mobileprovision" not in package.namelist()
    assert not any(item.startswith(app + "_CodeSignature/") for item in package.namelist())
    executable = package.read(app + info["CFBundleExecutable"])
    magic, cpu, _, filetype, command_count = struct.unpack_from("<IIIII", executable)
    assert (magic, cpu, filetype) == (0xFEEDFACF, 0x0100000C, 2)
    offset = 32
    platforms = []
    for _ in range(command_count):
        command, length = struct.unpack_from("<II", executable, offset)
        assert command != 0x1D, "Unexpected code signature in the unsigned build"
        if command == 0x32:
            platforms.append(struct.unpack_from("<I", executable, offset + 8)[0])
        offset += length
    assert platforms == [2], platforms
print(f"{path.name}: ZIP integrity and SHA-256 verified")
print(f"arm64 iOS device executable, iOS {info['MinimumOSVersion']} minimum, iPhone target")
print(f"SHA-256 {expected}")
