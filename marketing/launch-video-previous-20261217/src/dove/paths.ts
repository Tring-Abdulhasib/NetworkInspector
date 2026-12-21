// The pigeon from Scripts/make-icon.swift, as SVG paths in the icon's 1024-unit space (origin top left).
// make-icon.swift draws the bird inside a translate of (-6, 62); DOVE_OFFSET keeps that, so a dove drawn
// at the icon's size and position lands exactly on the icon's bird.

export const DOVE_OFFSET = {x: -6, y: 62};

/** Far wing, behind the body. Its shoulder is near (625, 500). */
export const farWing =
  'M600 505 C610 420 650 310 705 245 C715 232 725 226 735 225 C752 262 735 305 708 335 ' +
  'C698 365 684 395 675 425 C660 450 655 480 650 505 Z';

/** Body and head (the tail is split out so it can be drawn as its own piece). */
export const body =
  'M752 470 C748 432 705 420 676 440 C645 462 610 500 560 520 C500 545 420 565 360 590 ' +
  'L378 645 C455 680 555 690 620 645 C700 615 748 570 746 505 C750 492 753 480 752 470 Z';

/** The beak. */
export const beak = 'M748 462 C770 462 790 470 800 482 C785 490 765 494 749 492 Z';

/** The tail fan, overlapping the body a little at the join. */
export const tail = 'M372 586 L258 578 C222 600 210 660 232 690 L392 650 Z';

/** Near wing, raised and swept back, with the scalloped trailing edge of the flight feathers. Shoulder near (630, 500). */
export const nearWing =
  'M640 500 C610 400 550 310 470 250 C420 215 370 185 330 170 C322 168 316 172 318 178 ' +
  'Q330 225 372 250 Q372 292 410 315 Q410 360 450 380 Q450 427 492 445 Q493 490 540 515 ' +
  'C580 530 620 520 640 500 Z';

export const NEAR_SHOULDER = {x: 628, y: 498};
export const FAR_SHOULDER = {x: 626, y: 502};

/** The bird's centre in icon space (after DOVE_OFFSET), and its width in icon units. */
export const BIRD_CENTER = {x: 499, y: 491};
export const BIRD_WIDTH = 590;
