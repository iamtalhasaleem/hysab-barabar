import 'package:material_ui/material_ui.dart';

/// "I am a…" choices shown at sign-up and in the profile.
const occupations = <(String, IconData)>[
  ('Student', Icons.school_rounded),
  ('Professional', Icons.work_rounded),
  ('Business owner', Icons.storefront_rounded),
  ('Freelancer', Icons.laptop_mac_rounded),
  ('Homemaker', Icons.home_rounded),
  ('Retired', Icons.beach_access_rounded),
  ('Teacher', Icons.cast_for_education_rounded),
  ('Other', Icons.person_rounded),
];

const genders = <(String, IconData)>[
  ('Male', Icons.male_rounded),
  ('Female', Icons.female_rounded),
  ('Prefer not to say', Icons.visibility_off_rounded),
];

/// Who a person is to you (People page). "Other" lets you type your own.
const relationships = <(String, IconData)>[
  ('Family', Icons.family_restroom_rounded),
  ('Relative', Icons.diversity_3_rounded),
  ('Friend', Icons.favorite_rounded),
  ('Colleague', Icons.work_rounded),
  ('Neighbour', Icons.home_rounded),
  ('Customer', Icons.storefront_rounded),
  ('Business', Icons.business_center_rounded),
  ('Other', Icons.person_rounded),
];
