# Download Mac files on a Galaxy

Use **Overview → Browse this Mac → Start Sharing** while your phone shows live status. Read the warning first. Anyone with the temporary password on your local network could be the first to connect. The scope includes hidden files, private documents and any other readable regular file in your home folder. Keep the password private. Stop immediately if you suspect someone else connected.

1. Connect the Mac and Galaxy to the same trusted private network. Leave Overview open.
2. On the phone, open **Samsung My Files → Network storage → Add network storage → SFTP**. The labels and available protocols can vary by My Files version. [Samsung Community describes the network storage menu](https://community.samsung.com/in/conversations/tech-talk/Network-Storage/r2_20469486).
3. Enter the displayed server address and port. Enter **galaxy** for the username. Click **Reveal** on the Mac and type the temporary password on your phone. Never enter your Mac password. Compare the server fingerprint if shown and cancel on a mismatch.
4. Browse from the top-level folder and copy a non-sensitive file to Downloads on the Galaxy. The Mac denies uploads, renames, deletions and edits. macOS privacy controls can prevent access to some folders. Symbolic links, special files and other volumes are excluded.
5. Click **Stop Sharing**. Leaving Overview, locking or sleeping the Mac, losing the phone session, quitting Phone Link or reaching 15 minutes also ends the share. Closing a connection does not erase files already copied onto the phone.

## How it works

Link to Windows supplies phone connection and feature status. This fork's separate SFTP service handles browsing. Microsoft account pairing does not authenticate the SFTP client. Each session uses a new host key, a temporary random password and a dynamic port. The first successful client address is retained for the session. Do not save the connection as a permanent login. The app does not enable system-wide SSH or file sharing.

The helper binds one private IPv4 address on an active en interface. It accepts only private addresses in that subnet. If several adapters are active, check that the displayed address is reachable from your phone. Guest Wi-Fi, client isolation, a firewall or a denied local network permission can prevent a connection. Stop sharing and retry on a trusted network. Never forward the port to the internet.

## Reproduce the checks

Install Go 1.26 or newer, build the app, then run these commands on macOS. The first test uses loopback. The second also exercises the packaged executable on a private interface with a synthetic temporary home folder. No personal directory is used in these tests.

```sh
cd gui/mac/HomeShare
go test -race -run TestReadOnly ./...
PHONELINK_TEST_HELPER="$PWD/../build/DerivedData/Build/Products/Release/PhoneLink.app/Contents/Helpers/PhoneLinkHome" go test -count=1 -race ./...
go vet ./...
```
