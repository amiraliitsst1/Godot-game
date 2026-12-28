# Lai Keshi

Arcade driving game in Godot 4.7.2 (white Dena Plus, traffic, potholes, crash damage, Baloochi exhaust audio, 360° chase camera).

## Download site (Liquid Glass)

The website lives in `website/` and is published with `freebuff-site.json`.
It always hosts the full project zip at `download/lai-keshi.zip`.

After every game change, refresh the site and the zip:

```bash
python3 tools/build_site.py
```

Then deploy with the Sites tool. The zip is rebuilt from the current `main` files,
and `download.json` gets the new size, date and commit.
