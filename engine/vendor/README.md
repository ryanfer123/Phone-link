# Postcard feature selection

The phone-number parser enables Postcard’s defaults for both its build script and runtime. The Mac targets need the standard library serializer and do not use the optional heapless collections. The default would pull in heapless 0.7, for which no compatible fixed version is available.

Source is the [1.1.3 crate](https://crates.io/crates/postcard/1.1.3), SHA-256 `6764c3b5dd454e283a30e6dfe78e9b31096d9e32036b5d1eaac7a6119ccb9a24`. The src and tests directories, README and both licenses are unchanged. The only change in the normalized Cargo manifest sets the default feature list to empty. Remove the workspace patch when phonenumber allows disabling the feature or a compatible upstream release fixes it. To refresh, verify the registry digest and compare sources before applying the same feature change.
