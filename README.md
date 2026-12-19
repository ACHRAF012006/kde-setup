# mili-fid’s Plasma 6 items

In Setup Store refresh the catalog and select publisher **mili-fid**. Install individual items as needed. Each directory contains its manifest and install and uninstall scripts.

| Area | Item and purpose |
|---|---|
| Keyboard | [Plasma Shortcuts](items/setup/plasma-shortcuts/) maps Win+A, Q and W and moves the original actions to Win+Alt. |
| Desktops | [On-demand Desktops](items/ks/on-demand-desktops/) grows and trims workspaces and can move a window onto a new desktop. [Seamless Slide](items/fx/seamless-slide/) controls the transition. |
| Windows | [Five Tiles](items/ks/five-tiles/) automatically arranges up to five windows and opens another desktop for the sixth. [Panel-aware Zones](items/ks/panel-aware-zones/) fits zones to the available area. Install KZones first. |
| Panel | [Minimal Top Bar](items/setup/minimal-top-bar/) adjusts an existing panel. [Workspace Counter](items/widget/workspace-counter/) and [Now Playing](items/widget/nowplaying/) supply widgets. |
| Dashboard | [Clock Notch](items/app/clock-notch/) supplies the clock and dashboard. [Quiet Volume](items/setup/quiet-volume/) silences the volume feedback sound. |

For maintainers, edit the item on the `user/mili-fid` branch, test installation and removal, and bump the version in its store.json when releasing an update. Keep personal settings, account data and machine-specific backups in private storage.
