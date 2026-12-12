# AFO arm64 build

This tree builds the arm64 live image from the shared manifests in
`build/common/packages/` plus `build/arm64/packages/architecture.list.chroot`.

```sh
./scripts/prepare-live-build.sh arm64
./scripts/build-image.sh arm64
```

Debian maintains every package in these manifests. AFO-original files are
copied from `build/common/includes.chroot/` until they are packaged as
`afo-*` components.
