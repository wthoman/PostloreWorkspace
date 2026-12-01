# App icon renderer

Draws the icon with the app's own avatar code, so the character matches the app exactly.

```sh
cd tools/AppIcon
P=../../Postlore
swiftc -parse-as-library -o render RenderIcon.swift $P/Models/Models.swift $P/Models/Config.swift $P/DesignSystem/Theme.swift $P/DesignSystem/AvatarView.swift $P/DesignSystem/LoreSceneView.swift
./render   # writes icon.png (1024×1024)
python3 -c "from PIL import Image; Image.open('icon.png').convert('RGB').save('$P/Assets.xcassets/AppIcon.appiconset/AppIcon.png')"
```

The last step removes the alpha channel, which App Store icons can't have.
