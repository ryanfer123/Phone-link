"""Read a trusted local Phone Link package without extracting any payload."""
import collections
import hashlib
import io
import os
import struct
import sys
import xml.etree.ElementTree as ET
import zipfile

path = sys.argv[1]
digest = hashlib.sha256()
with open(path, "rb") as stream:
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(chunk)
print(os.path.getsize(path), digest.hexdigest())
with zipfile.ZipFile(path) as bundle:
    manifest = ET.fromstring(bundle.read("AppxMetadata/AppxBundleManifest.xml"))
    print(len(bundle.infolist()), manifest.find("{*}Identity").attrib)
    for package in manifest.findall(".//{*}Package"):
        if package.get("Type") != "application":
            continue
        name = package.get("FileName").replace("\\", "/")
        print(name, [t.attrib for t in package.findall(".//{*}TargetDeviceFamily")])
        if package.get("IsStub") == "true":
            continue
        with zipfile.ZipFile(io.BytesIO(bundle.read(name))) as app:
            print(len(app.infolist()), collections.Counter(
                n.split("/")[1] for n in app.namelist() if n.startswith("Assets/")))
            for node in ET.fromstring(app.read("AppxManifest.xml")).iter():
                tag = node.tag.split("}")[-1]
                if tag in {"Application", "PackageDependency", "Protocol", "Extension",
                           "Capability", "DeviceCapability", "TargetDeviceFamily"}:
                    print(tag, node.attrib)
            for n in app.namelist():
                if n.endswith((".exe", ".dll", ".winmd")):
                    with app.open(n) as binary:
                        data = binary.read(4096)
                    offset = struct.unpack_from("<I", data, 60)[0]
                    signature, machine = struct.unpack_from("<4sH", data, offset)
                    print(n, signature, hex(machine))
