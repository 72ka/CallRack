Name:       harbour-sidbox
Summary:    SID groove box
Version:    0.7
Release:    1
License:    GPLv3
URL:        https://github.com/72ka/CallRack
Source0:    %{name}-%{version}.tar.bz2

Requires:   sailfishsilica-qt5 >= 0.10.9

BuildRequires:  pkgconfig(sailfishapp) >= 1.0.2
BuildRequires:  pkgconfig(Qt5Core)
BuildRequires:  pkgconfig(Qt5Qml)
BuildRequires:  pkgconfig(Qt5Quick)
BuildRequires:  pkgconfig(Qt5Gui)
BuildRequires:  pkgconfig(libpulse-simple)
BuildRequires:  pkgconfig(audioresource)
BuildRequires:  desktop-file-utils

%description
A live Commodore SID (reSID) groove box: three voices (drums, bass, lead) with
toggleable loops, controlled in real time from the keypad. Includes the reSID
engine (GPL) by Dag Lem.

%prep
%setup -q -n %{name}-%{version}

%build
%qmake5
%make_build

%install
%qmake5_install

%files
%defattr(-,root,root,-)
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png
