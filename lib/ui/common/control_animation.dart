import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

const controlSpring = SpringDescription(mass: 1, stiffness: 500, damping: 39);

const controlTolerance = Tolerance(distance: .0005, velocity: .008);
