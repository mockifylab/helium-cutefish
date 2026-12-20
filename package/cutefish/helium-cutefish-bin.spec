%define version 0.23.4.1
%global debug_package %{nil}

Name:    helium-cutefish-bin
Summary: Helium, with a Cutefish-styled interface
Version: %{version}
Release: 1%{?dist}
Group:   web
License: GPL-3.0
URL:     https://github.com/imputnet/helium-linux

# The tarball is produced by package/cutefish/package-cutefish.sh from a local
# build of this fork.  There is no published download for it, so no Source0 URL
# is given here - mkdeb-cutefish.sh drops the tarball into SOURCES itself.
Source0: helium-cutefish-%{version}-x86_64_linux.tar.xz
Source1: com.cutefish.helium.metainfo.xml

%if 0%{?debbuild}
Packager: Helium Cutefish Edition <helium@localhost>
Provides: www-browser
%endif

# Same recommendations as upstream helium-bin.spec, which are based on
# chrome/installer/linux/{debian,rpm}/additional_deps.
Recommends: ca-certificates, xdg-utils
%if 0%{?debbuild}
Recommends: fonts-liberation, libvulkan1
%else
Recommends: liberation-fonts, vulkan-loader
%endif

%description
Helium is a private, fast, and honest web browser based on Chromium.  This
edition rebuilds it with an interface that follows the Cutefish OS desktop
toolkit: window frame and caption buttons, corner radii, spacing, and the
toolkit's button, scrollbar and state colours.

%prep
%ifarch x86_64 amd64
%setup -q -n helium-cutefish-%{version}-x86_64_linux
%endif

%ifarch aarch64 arm64
%setup -q -T -b 0 -n helium-cutefish-%{version}-arm64_linux
%endif

%build
# Prebuilt binaries: this package repacks the output of a source build.

%install
%define helium_base /opt/helium-cutefish
%define heliumdir %{buildroot}%{helium_base}

mkdir -p %{heliumdir} \
         %{buildroot}%{_bindir} \
         %{buildroot}%{_datadir}/applications \
         %{buildroot}%{_datadir}/metainfo

cp -a . %{heliumdir}

%if 0%{?debbuild}
sed -Ei "s/(CHROME_VERSION_EXTRA=).*/\1deb-cutefish/" \
    %{heliumdir}/helium-cutefish-wrapper
%else
sed -Ei "s/(CHROME_VERSION_EXTRA=).*/\1rpm-cutefish/" \
    %{heliumdir}/helium-cutefish-wrapper
%endif

install -m 644 com.cutefish.helium.desktop \
    %{buildroot}%{_datadir}/applications/

install -m 644 %{SOURCE1} \
    %{buildroot}%{_datadir}/metainfo/com.cutefish.helium.metainfo.xml

# icons/ is the hicolor tree rendered by package/cutefish/make_icons.py
cp -a icons/hicolor %{buildroot}%{_datadir}/icons/

ln -sf %{helium_base}/helium-cutefish-wrapper \
    %{buildroot}%{_bindir}/helium-cutefish

%files
%defattr(-,root,root,-)
%{helium_base}/
%{_bindir}/helium-cutefish
%{_datadir}/applications/com.cutefish.helium.desktop
%{_datadir}/metainfo/com.cutefish.helium.metainfo.xml
%{_datadir}/icons/hicolor/*/apps/helium-cutefish.png
%{_datadir}/icons/hicolor/scalable/apps/helium-cutefish.svg

%post
/usr/bin/update-desktop-database > /dev/null 2>&1 || :
/bin/touch --no-create %{_datadir}/icons/hicolor > /dev/null 2>&1 || :

if command -v apparmor_parser > /dev/null 2>&1 && [ -d /etc/apparmor.d ]; then
    cp %{helium_base}/apparmor.cfg /etc/apparmor.d/helium-cutefish-bin
    apparmor_parser -r -W -T /etc/apparmor.d/helium-cutefish-bin || :
fi

%postun
/usr/bin/update-desktop-database > /dev/null 2>&1 || :
case "$1" in
    0|remove|purge)
        /bin/touch --no-create %{_datadir}/icons/hicolor > /dev/null 2>&1
        /usr/bin/gtk-update-icon-cache %{_datadir}/icons/hicolor > /dev/null 2>&1 || :

        if [ -f /etc/apparmor.d/helium-cutefish-bin ]; then
            if command -v apparmor_parser > /dev/null 2>&1; then
                apparmor_parser -R /etc/apparmor.d/helium-cutefish-bin || :
            fi
            rm -f /etc/apparmor.d/helium-cutefish-bin
        fi
        ;;
esac

%posttrans
/usr/bin/gtk-update-icon-cache %{_datadir}/icons/hicolor > /dev/null 2>&1 || :

%changelog
%if "%{_vendor}" != "debbuild"
%autochangelog
%endif
