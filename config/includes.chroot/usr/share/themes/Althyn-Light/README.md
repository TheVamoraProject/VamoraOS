# Althyn-Light window theme

Openbox 3 decorations built to match the Althyn Settings app — same zinc
palette, same 46px left-aligned title bar, same lucide icon set, same
neutral hover pill on all three window controls (no red close button).

This is the light variant; the other is
`Althyn-Dark`.

## What's in the box

```
Althyn-Light/
├── openbox-3/
│   ├── themerc          Openbox 3 theme
│   ├── *.xbm            active button masks (10px by default)
│   └── set-button-size.sh     swap the active set
└── README.md
```

## Install

Openbox reads theme folders from `~/.themes`:

```sh
mkdir -p ~/.themes
cp -r Althyn-Light ~/.themes/
```

For Openbox you can instead double-click `Althyn-Light.obt`, or:

```sh
obconf --install Althyn-Light.obt
```

## Openbox — pick the theme

```xml
<theme>
  <name>Althyn-Light</name>
  <titleLayout>LIMC</titleLayout>
  <keepBorder>yes</keepBorder>
  <font place="ActiveWindow">
    <name>Inter</name><size>10</size>
    <weight>bold</weight><slant>normal</slant>
  </font>
  <font place="InactiveWindow">
    <name>Inter</name><size>10</size>
    <weight>normal</weight><slant>normal</slant>
  </font>
  <font place="MenuItem">
    <name>Inter</name><size>10</size>
    <weight>normal</weight><slant>normal</slant>
  </font>
</theme>
```

That block lives in `~/.config/openbox/rc.xml`. `LIMC` puts the label first
and then `−`, `□`, `×` on the right, matching `windowControls` in
`main.qml`. Apply with `openbox --reconfigure`.

If Inter is not installed, install it or pick another font.

## If the Openbox buttons look wrong

Openbox sizes titlebar buttons from the title font:

```
label_height = title font height
button_size  = label_height - 2
```

An oversized mask is clipped, never scaled. The active masks here are 10px;
if they look cut off, drop a size:

```sh
cd ~/.themes/Althyn-Light/openbox-3
./set-button-size.sh 8
openbox --reconfigure
```

If they look too small, use `12`, `14`, or `16`, or raise the title font.

## Notes / limitations

- Openbox draws square button backgrounds, so the hover pill is a rectangle.
- Openbox has no rounded window corners.
- The OSD fill uses `#7dd3fc`, the default `accentColor`.
