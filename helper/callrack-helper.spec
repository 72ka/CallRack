Name:       callrack-helper
Version:    %{ver}
Release:    1
Summary:    Lets CallRack install and remove apps without a root prompt
License:    MIT
URL:        https://github.com/72ka/CallRack
BuildArch:  noarch
Requires:   PackageKit
%define debug_package %{nil}
%define __os_install_post %{nil}

%description
A small background service for CallRack. The CallRack app runs sandboxed and
cannot install or remove packages itself, so it asks this helper to do it. The
helper only ever acts on packages that are listed in the CallRack feed, nothing
else. It is needed to install apps that pull in extra packages (for example Pure
Maps and its map libraries) and to remove apps from inside CallRack. Install it
once (like any CallRack app); removing it just turns those features off.

%install
install -Dm755 %{src}/callrack-helper %{buildroot}/usr/libexec/callrack-helper
install -Dm644 %{src}/callrack-helper.service %{buildroot}/usr/lib/systemd/system/callrack-helper.service
install -Dm644 %{src}/callrack-helper.desktop %{buildroot}/usr/share/applications/callrack-helper.desktop
# Keep the version marker CallRack reads in step with the package version, so the
# helper never shows as "update available" after it has actually been updated.
sed -i "s/^X-CallRack-Version=.*/X-CallRack-Version=%{version}/" \
    %{buildroot}/usr/share/applications/callrack-helper.desktop

%post
systemctl daemon-reload || :
systemctl enable callrack-helper.service || :
# restart (not just enable --now) so an *update* actually reloads the new helper script
systemctl restart callrack-helper.service || :

%preun
if [ $1 -eq 0 ]; then
    systemctl disable --now callrack-helper.service || :
fi

%postun
systemctl daemon-reload || :

%files
%defattr(-,root,root,-)
/usr/libexec/callrack-helper
/usr/lib/systemd/system/callrack-helper.service
/usr/share/applications/callrack-helper.desktop
