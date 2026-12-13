'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const THREE = require('../assets/avatar/three.global.js');
const avatar = require('../assets/avatar/papyjarvis_avatar.js');

assert.deepEqual(Object.keys(avatar.PHASES), ['idle', 'listening', 'thinking', 'executing', 'speaking']);
assert.equal(avatar.FRAME.fov, 35);
assert.equal(avatar.FRAME.camY, 0.18);
assert.equal(avatar.FRAME.camZ, 6.8);

// The procedural rig is deliberately testable in Node: construction must not
// access document, window, or WebGL, and the solid bounds exclude particles.
const rig = avatar.buildBust();
assert.ok(rig.bust instanceof THREE.Group);
assert.ok(rig.head instanceof THREE.Group);
assert.ok(rig.jawPivot instanceof THREE.Group);
assert.ok(rig.reactorCore instanceof THREE.Mesh);
assert.equal(rig.eyes.length, 2);
assert.equal(rig.particleSpeeds.length, 140);
assert.ok(rig.metrics.min.y < 0 && rig.metrics.max.y > 2);

// Match the overlay anchor against three.js' camera projection. This keeps
// Flutter's chest glow/ripple aligned when the shared camera constants change.
const camera = new THREE.PerspectiveCamera(avatar.FRAME.fov, 1, 0.1, 100);
camera.position.set(0, avatar.FRAME.camY, avatar.FRAME.camZ);
camera.lookAt(0, avatar.FRAME.camY, 0);
camera.updateMatrixWorld(true);
const reactorWorld = new THREE.Vector3(0, 0.08, 0.63);
const projected = reactorWorld.project(camera);
const actualFraction = 0.5 - projected.y / 2;
const helperFraction = avatar.getReactorScreenFraction();
assert.ok(Math.abs(actualFraction - helperFraction) < 1e-9,
  `overlay fraction ${helperFraction} differs from projected reactor ${actualFraction}`);
assert.ok(helperFraction > 0.5 && helperFraction < 0.53,
  `reactor should sit just below the vertical center, got ${helperFraction}`);
const hudSource = fs.readFileSync('lib/widgets/papyjarvis_hud_widget.dart', 'utf8');
const flutterAnchor = hudSource.match(/Keep aligned to the three\.js reactor projection[\s\S]*?final cy = size\.height \* ([0-9.]+);/);
assert.ok(flutterAnchor, 'Flutter chest overlay anchor is missing');
assert.ok(Math.abs(Number(flutterAnchor[1]) - helperFraction) < 0.00001,
  `Flutter chest overlay ${flutterAnchor[1]} does not match camera projection ${helperFraction}`);

console.log(`avatar rig ok; chest overlay at ${(helperFraction * 100).toFixed(2)}% of view height`);
