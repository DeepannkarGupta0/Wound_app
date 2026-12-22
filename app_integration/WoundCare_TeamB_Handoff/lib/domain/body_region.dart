enum BodySide {
  front('front'),
  back('back');

  const BodySide(this.key);

  /// Stable value saved in the database. Never change it.
  final String key;

  static BodySide fromKey(String key) => values.firstWhere((s) => s.key == key);
}

/// A selectable place on the body diagram.
///
/// [key] is saved in the database, so never rename an existing key.
/// Geometry is in a 200 × 400 "diagram unit" box; the widget scales it to
/// the screen. In the FRONT view the patient's right side appears on the
/// viewer's LEFT (like looking at another person); in the BACK view right
/// is on the right.
enum BodyRegion {
  head('head', BodySide.front, 74, 10, 52, 52, round: true),
  chest('chest', BodySide.front, 66, 70, 68, 70),
  abdomen('abdomen', BodySide.front, 68, 144, 64, 52),
  rightArm('right_arm', BodySide.front, 38, 74, 24, 94),
  leftArm('left_arm', BodySide.front, 138, 74, 24, 94),
  rightHand('right_hand', BodySide.front, 34, 172, 28, 34),
  leftHand('left_hand', BodySide.front, 138, 172, 28, 34),
  rightThigh('right_thigh', BodySide.front, 70, 200, 28, 82),
  leftThigh('left_thigh', BodySide.front, 102, 200, 28, 82),
  rightLeg('right_leg', BodySide.front, 72, 286, 24, 76),
  leftLeg('left_leg', BodySide.front, 104, 286, 24, 76),
  rightFoot('right_foot', BodySide.front, 60, 366, 36, 26),
  leftFoot('left_foot', BodySide.front, 104, 366, 36, 26),

  // Back view (patient's left on the viewer's left).
  backOfHead('back_of_head', BodySide.back, 74, 10, 52, 52, round: true),
  upperBack('upper_back', BodySide.back, 66, 70, 68, 70),
  lowerBack('lower_back', BodySide.back, 68, 144, 64, 36),
  leftElbow('left_elbow', BodySide.back, 38, 74, 24, 94),
  rightElbow('right_elbow', BodySide.back, 138, 74, 24, 94),
  leftButtock('left_buttock', BodySide.back, 68, 184, 31, 44),
  rightButtock('right_buttock', BodySide.back, 101, 184, 31, 44),
  leftCalf('left_calf', BodySide.back, 70, 232, 28, 130),
  rightCalf('right_calf', BodySide.back, 102, 232, 28, 130),
  leftHeel('left_heel', BodySide.back, 68, 366, 30, 26),
  rightHeel('right_heel', BodySide.back, 102, 366, 30, 26);

  const BodyRegion(this.key, this.side, this.x, this.y, this.width, this.height, {this.round = false});

  final String key;
  final BodySide side;
  final double x, y, width, height;
  final bool round;

  static const double diagramWidth = 200;
  static const double diagramHeight = 400;

  static List<BodyRegion> forSide(BodySide side) => values.where((r) => r.side == side).toList();

  static BodyRegion fromKey(String key) => values.firstWhere((r) => r.key == key);
}
