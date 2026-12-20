# Changed files — VMware graphics: modesetting + software greeter (2026-12-20)

Adrian b84b8c5c: install completes, live paints, first boot installed
black-with-cursor, TTY blank, VMware 3D off AND on fail. Generic
AMD/Intel drivers already present (video-all) and irrelevant in
VMware (SVGA3D/vmwgfx). Changes: explicit xserver-xorg/video-all/
vesa/fbdev/libgl1-mesa-dri amd64 manifest; xorg.conf.d vmwgfx ->
modesetting+glamor; SDDM greeter software GL; apt build-proxy scrub
hook; regression test; release manifest/SBOM/SHA256SUMS refreshed.
New AMD64 ISO b3c07451...13cc (2,838,200,320 B, 2,317 packages,
single kernel 6.12.122). Tests 175 OK + desktop 16 + installation
26, validate OK. Boot/install/login unproven. Not uploaded.
