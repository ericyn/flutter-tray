## 0.0.4

- Overlay the standard drag handle so sheet content can paint continuously to
  the rounded top edge, matching pre-package sheet layouts.
- Restore the dim-only modal barrier by default; background blur remains
  available through `barrierBlurSigma` as an opt-in.

## 0.0.3

- Blur the full modal barrier behind trays, including system inset areas.
- Add `barrierBlurSigma` to customize or disable the backdrop blur.

## 0.0.2

- Increase the default floating tray border radius from 32 to 52.

## 0.0.1

- Introduce Flutter Tray with content-sized, keyed page transitions.
- Add standard and fully rounded floating presentations.
- Add arbitrary primary actions, action bars, and fully custom child layouts.
- Add page specs, scaffold slots, and action visibility policies.
- Add dismissal-attempt and keyboard-dismiss behavior.
- Add content, pixel, and viewport detents with fixed or stepless snap grids.
- Respect reduced-motion preferences without a third-party runtime dependency.
