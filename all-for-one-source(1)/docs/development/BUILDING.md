# Building All For One

## Reference host

- Debian 13 (Trixie)
- 8 CPU cores minimum
- 16 GB RAM minimum, 32 GB preferred
- 150 GB free disk minimum, 250 GB preferred
- QEMU/KVM for boot and installer tests

Install the initial tools on Debian 13:

```sh
sudo apt update
sudo apt install -y git live-build debootstrap squashfs-tools xorriso   qemu-system-x86 qemu-system-arm qemu-efi-aarch64 ovmf   qemu-user-static binfmt-support python3
```

For ARM64 images on an AMD64 host, enable QEMU user emulation before the
first build:

```sh
sudo update-binfmts --enable qemu-aarch64
sudo systemctl restart systemd-binfmt
```

Native ARM64 builders remain the release-validation target.

## Validate the scaffold

```sh
make validate
make test
./scripts/check-host.sh
```

## Prepare and build an image

```sh
./scripts/build-image.sh amd64
./scripts/build-image.sh arm64
```

The build script copies shared manifests, hooks, and AFO overlay files into
the architecture tree, then runs `lb build`. Debian maintains every package
in the manifests. AFO does not patch or rebuild Debian packages.

## QEMU smoke test

```sh
./scripts/test-qemu.sh amd64 path/to/all-for-one-amd64.iso
./scripts/test-qemu.sh arm64 path/to/all-for-one-arm64.iso
```

AMD64 images include Debian contrib `steam-installer`, `steam-devices`,
and i386 Mesa graphics libraries by default. The actual Valve Steam client
is downloaded per-user on first launch. ARM64 images do not include Steam
because Debian has no native ARM64 Steam client package.

Record the exact commit, Debian snapshot, package manifest, image hash,
QEMU version, firmware, and result for every boot/install test.
