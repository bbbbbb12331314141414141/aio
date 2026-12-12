# AFO amd64 build

This tree builds the amd64 live image from the shared manifests in
`build/common/packages/` plus `build/amd64/packages/architecture.list.chroot`.

```sh
./scripts/prepare-live-build.sh amd64
./scripts/build-image.sh amd64
```

Debian maintains every package in these manifests. AFO-original files are
copied from `build/common/includes.chroot/` until they are packaged as
`afo-*` components.
