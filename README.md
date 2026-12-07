# TacoLinux core - The core of TacoLinux.
TacoLinux core is an opensource linux distro and its just here to prove 
that distros dont need to be based on any other distro like (arch, ubuntu, debian, void, etc) 
its minimal by design and now on update 26.2 no longer includes Nix or XBPS. 

The legacy tacolinux repo is on taco-pepe/TacoLinux and will no longer be maintained. 

# Users
By defualt TacoLinux core has 2 main users 
- taco: The starting user account 
- root: The root user account 

the defualt password for both is PASSWD and its recommended to change the password after first login 


# Package manager
The package manager for tacolinux is tcpm a source based package manager.
The usage is:
```
tcpm install <name>
tcpm <name>
tcpm deps <name>
tcpm info <name>
tcpm list
tcpm remove <name>
tcpm install <git-url|tarbal-url|local-dir> <name>
```

The package manager has a handy feature called Easy installs. its a list of packages you can install 
just by running ``tcpm <name>``. the packages in this list are:
```
python, gcc, hyprland (plus their dep/toolchain recipes: zlib openssl libffi ncurses readline sqlite bzip2 xz gmp mpfr mpc make cmake meson ninja pkgconf wayland wayland-protocols libxkbcommon libdrm libinput pixman cairo pango seatd
```
its a small list but it will be expanded later on.


Also for packages that cannot be auto resolved for deps. add a recipe on
```
/usr/share/tcpm/recipes/<name>.recipe
```

and example recipe is:
```
NAME=name
VERSION=version
URL=url_to_git_repo_or_tarbal
DEPS="dep1 dep2"

# optional (auto-detected if omitted): autotools|cmake|meson|make|python|cargo|go|custom
BUILD_SYS=autotools
CONFIGURE_ARGS=""
# CMAKE_ARGS="..."
# MESON_ARGS="..."
# MAKE_ARGS="..."
# GIT_SUBMODULES=yes   # for git URLs that need submodules
# SOURCE_DIR="subdir"   # build from a subdir of the extracted source
```
for packages that need extra, custom steps. make a do_build() (example used is openssl)
```
NAME=openssl
VERSION=3.3.2
URL=https://www.openssl.org/source/openssl-${VERSION}.tar.gz
DEPS="zlib"

do_build() {
    ./config --prefix="$PREFIX" --openssldir=/etc/ssl shared zlib
    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install_sw
}
```

# license
TacoLinux core is licensed under GPLv3-only.

# Donating.
No.
