# Kanaria — Final App Icon Handoff

## Status
Approved final direction: use the **right-hand, slightly brighter charcoal** version from the final comparison.

## Visual reference
See `Kanaria_Final_Icon_Reference.png`. Treat this image as the approved visual target; do not redesign it.

## Design direction
- App: Kanaria — Japanese-language keyboard for iOS
- Composition: bold diagonal canary + keyboard keys, both following the same upward-right movement
- Bird: clean, expressive canary silhouette/outline hybrid; bright yellow body with a warm yellow-to-orange accent in the wing and beak
- Background: slightly brighter charcoal (not pure black)
- Keys: light warm gray / neutral gray-beige, between the earlier warm-gray and neutral-gray explorations
- Overall feel: minimal, distinctive, polished; the bird and keyboard should read as one integrated mark
- No extra dots, sparkles, text, or decorative elements

## Production source
`kanaria-icon.svg` is the production vector source (approved 2026-12-05). It was vectorized from `reference.png`, then:
- the white border and rounded-corner background were replaced by a full-bleed rect using the same gradient, and the canvas was cropped to the square (viewBox `57 57 1141 1141`);
- non-dark paths got a same-color 1.6px stroke to hide hairline seams between color bands;
- the blotchy dark interior of the bird was flattened to `rgb(24,24,25)`.

`Sources/Assets.xcassets/AppIcon.appiconset/icon.png` is rendered from it at 1024x1024 (opaque RGB, no alpha), e.g. `rsvg-convert kanaria-icon.svg -o icon.png`.

## Implementation notes
- Keep the approved composition, proportions, colors, and diagonal angle as close to the reference as practical.
- The attached PNG is a visual reference, not a guaranteed production-ready iOS asset or editable vector source.
- For production, recreate/export a clean square, full-bleed app-icon source at the required resolution(s), preferably as vector artwork or a high-resolution PNG. Let iOS apply its own app-icon corner mask rather than baking a white border into the artwork.
- Preserve legibility at small icon sizes.
