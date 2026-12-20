# Repackages Google's official Antigravity Linux tarball as an openSUSE RPM.
# The payload is byte-identical to the tarball: no stripping, no patching,
# same file modes. Built by scripts/build-rpm.sh;
# see https://github.com/sbarkar/antigravity-rpm

%global debug_package %{nil}
%global __os_install_post %{nil}
%global __brp_strip %{nil}
%define _build_id_links none
# Bundled Chromium/Electron libraries are private to the app.
# language_server imports _dl_get_tls_static_info as a *weak* GLIBC_PRIVATE
# symbol; no package provides that version tag and the binary runs without it.
%global __provides_exclude_from ^/opt/antigravity/.*$
%global __requires_exclude ^(libffmpeg\\.so|libvulkan\\.so\\.1|libvk_swiftshader\\.so|ld-linux-x86-64\\.so\\.2\\(GLIBC_PRIVATE\\)).*$

Name:           antigravity
Version:        %{upstream_version}
Release:        1
Summary:        Google Antigravity agent platform (official Google build, repackaged)
License:        SUSE-NonFree
URL:            https://antigravity.google/
ExclusiveArch:  x86_64
AutoReqProv:    yes

Requires:       xdg-utils
Requires:       hicolor-icon-theme

%description
Google's official Antigravity desktop app for Linux, taken unmodified from
the tarball on Google's download page and repackaged as an RPM.
Not built or supported by Google.

%prep
%build

%install
mkdir -p %{buildroot}/opt/antigravity %{buildroot}%{_bindir}
cp -a %{payload}/. %{buildroot}/opt/antigravity/
ln -s /opt/antigravity/%{main_exe} %{buildroot}%{_bindir}/antigravity
install -Dm0644 %{extras}/antigravity-app.desktop \
  %{buildroot}%{_datadir}/applications/antigravity-app.desktop
install -Dm0644 %{icon} \
  %{buildroot}%{_datadir}/icons/hicolor/512x512/apps/antigravity.png

%post
update-desktop-database -q %{_datadir}/applications >/dev/null 2>&1 || :
gtk-update-icon-cache -q -t %{_datadir}/icons/hicolor >/dev/null 2>&1 || :

%postun
update-desktop-database -q %{_datadir}/applications >/dev/null 2>&1 || :
gtk-update-icon-cache -q -t %{_datadir}/icons/hicolor >/dev/null 2>&1 || :

%files
/opt/antigravity
%{_bindir}/antigravity
%{_datadir}/applications/antigravity-app.desktop
%{_datadir}/icons/hicolor/512x512/apps/antigravity.png
