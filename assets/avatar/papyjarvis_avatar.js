/*
 * PapyJarvis — Live 3D Iron Man Avatar (three.js r160)
 * Procedural, lightweight hologram bust with phase-driven motion.
 *
 * Flutter bridge API: PJ.setPhase('speaking'), PJ.setColor('#00E5FF'),
 * PJ.setTilt(x, y) (radians). In a standalone browser it cycles phases and
 * responds to pointer drag.
 */
(function (root, factory) {
  'use strict';
  if (typeof module === 'object' && module.exports) {
    module.exports = factory(require('./three.global.js'));
  } else {
    root.PJAvatarScene = factory(root.THREE);
  }
})(typeof self !== 'undefined' ? self : this, function (THREE) {
  'use strict';

  var FRAME = Object.freeze({ fov: 35, camY: 0.18, camZ: 6.8 });
  var PHASES = Object.freeze({
    idle:      { swayAmp: 0.05, swayHz: 0.22, nod: 0,     look: 0,    eye: 1,   react: 1,   jaw: 0 },
    listening: { swayAmp: 0.02, swayHz: 0.45, nod: -0.05, look: 0,    eye: 1.7, react: 1.9, jaw: 0 },
    thinking:  { swayAmp: 0.05, swayHz: 0.55, nod: 0.02,  look: 0.34, eye: 1.25,react: 1.35,jaw: 0 },
    executing: { swayAmp: 0.09, swayHz: 1.5,  nod: 0.03,  look: 0.18, eye: 1.5, react: 2.1, jaw: 0 },
    speaking:  { swayAmp: 0.04, swayHz: 0.8,  nod: 0.035, look: 0.06, eye: 1.45,react: 1.7, jaw: 1 }
  });

  function makeMaterials() {
    return {
      red: new THREE.MeshStandardMaterial({ color: 0xa61522, metalness: 0.35, roughness: 0.42 }),
      redDark: new THREE.MeshStandardMaterial({ color: 0x7a0f1a, metalness: 0.35, roughness: 0.5 }),
      gold: new THREE.MeshStandardMaterial({ color: 0xd4a017, metalness: 0.55, roughness: 0.32 }),
      dark: new THREE.MeshStandardMaterial({ color: 0x14161c, metalness: 0.3, roughness: 0.6 }),
      silver: new THREE.MeshStandardMaterial({ color: 0xb8bfc9, metalness: 0.7, roughness: 0.28 }),
      eye: new THREE.MeshBasicMaterial({ color: 0xcff6ff }),
      mouth: new THREE.MeshBasicMaterial({ color: 0x05070a }),
      core: new THREE.MeshBasicMaterial({ color: 0x9febff }),
      wire: new THREE.MeshBasicMaterial({ color: 0x00e5ff, wireframe: true, transparent: true, opacity: 0.055, depthWrite: false })
    };
  }

  function buildBust() {
    var M = makeMaterials();
    var bust = new THREE.Group();
    var head = new THREE.Group();
    head.position.y = 1.46;
    bust.add(head);

    var helmet = new THREE.Mesh(new THREE.SphereGeometry(0.62, 40, 28), M.red);
    helmet.scale.set(0.88, 1, 0.94);
    head.add(helmet);
    var wire = new THREE.Mesh(new THREE.SphereGeometry(0.63, 18, 12), M.wire);
    wire.scale.set(0.89, 1.025, 0.96);
    head.add(wire);

    // Curved gold faceplate over the forward hemisphere.
    var face = new THREE.Mesh(new THREE.SphereGeometry(0.635, 40, 24, Math.PI / 2 - 1, 2, Math.PI * 0.4, Math.PI * 0.22), M.gold);
    face.scale.set(0.88, 1, 0.94);
    head.add(face);
    var interior = new THREE.Mesh(new THREE.SphereGeometry(0.628, 28, 16, Math.PI / 2 - 1.04, 2.08, Math.PI * 0.57, Math.PI * 0.21), M.mouth);
    interior.scale.set(0.88, 1, 0.94);
    head.add(interior);

    var pivotY = Math.cos(0.61 * Math.PI) * 0.635;
    var jawPivot = new THREE.Group();
    jawPivot.position.y = pivotY;
    head.add(jawPivot);
    var jawGeometry = new THREE.SphereGeometry(0.635, 40, 20, Math.PI / 2 - 0.92, 1.84, 0.61 * Math.PI, 0.15 * Math.PI);
    jawGeometry.translate(0, -pivotY, 0);
    var jaw = new THREE.Mesh(jawGeometry, M.gold);
    jaw.scale.set(0.88, 1, 0.94);
    jawPivot.add(jaw);
    var mouthSlit = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.034, 0.045), M.mouth);
    mouthSlit.position.set(0, -0.30 - pivotY, 0.53);
    jawPivot.add(mouthSlit);

    var eyes = [];
    [-1, 1].forEach(function (side) {
      var eye = new THREE.Mesh(new THREE.BoxGeometry(0.185, 0.052, 0.05), M.eye);
      eye.position.set(side * 0.155, 0.075, 0.552);
      eye.rotation.y = -side * 0.18;
      eye.rotation.z = side * 0.09;
      head.add(eye);
      eyes.push(eye);
      var eyeGlow = new THREE.Mesh(new THREE.SphereGeometry(0.085, 12, 8), new THREE.MeshBasicMaterial({ color: 0x9febff, transparent: true, opacity: 0.18, depthWrite: false }));
      eyeGlow.position.set(side * 0.155, 0.075, 0.56);
      head.add(eyeGlow);
    });
    [-1, 1].forEach(function (side) {
      var pod = new THREE.Mesh(new THREE.CylinderGeometry(0.115, 0.115, 0.07, 20), M.gold);
      pod.rotation.z = Math.PI / 2;
      pod.position.set(side * 0.552, 0.02, 0);
      head.add(pod);
    });

    var neck = new THREE.Mesh(new THREE.CylinderGeometry(0.24, 0.29, 0.4, 24), M.dark);
    neck.position.y = 0.70;
    bust.add(neck);
    var collar = new THREE.Mesh(new THREE.TorusGeometry(0.30, 0.05, 10, 28), M.gold);
    collar.rotation.x = Math.PI / 2;
    collar.position.y = 0.545;
    bust.add(collar);

    var chest = new THREE.Mesh(new THREE.SphereGeometry(1, 40, 28), M.red);
    chest.scale.set(1.06, 0.8, 0.66);
    chest.position.y = -0.12;
    bust.add(chest);
    var chestPlate = new THREE.Mesh(new THREE.SphereGeometry(1.012, 32, 20, Math.PI / 2 - 0.62, 1.24, 0.3 * Math.PI, 0.3 * Math.PI), M.gold);
    chestPlate.scale.set(1.06, 0.8, 0.66);
    chestPlate.position.y = -0.12;
    bust.add(chestPlate);

    var reactor = new THREE.Group();
    reactor.position.set(0, 0.08, 0.63);
    bust.add(reactor);
    var reactorRing = new THREE.Mesh(new THREE.TorusGeometry(0.21, 0.05, 12, 36), M.silver);
    reactor.add(reactorRing);
    var innerRing = new THREE.Mesh(new THREE.TorusGeometry(0.13, 0.028, 10, 28), M.silver);
    innerRing.position.z = 0.018;
    reactor.add(innerRing);
    var core = new THREE.Mesh(new THREE.CircleGeometry(0.115, 32), M.core);
    core.position.z = 0.03;
    reactor.add(core);
    var reactorLight = new THREE.PointLight(0x9febff, 1.6, 6, 2);
    reactorLight.position.set(0, 0.1, 1);
    bust.add(reactorLight);

    [-1, 1].forEach(function (side) {
      var pauldron = new THREE.Mesh(new THREE.SphereGeometry(0.44, 28, 20), M.red);
      pauldron.scale.set(1.15, 0.78, 1);
      pauldron.position.set(side * 0.98, 0.50, 0);
      bust.add(pauldron);
      var arm = new THREE.Mesh(new THREE.CylinderGeometry(0.30, 0.26, 1, 20), M.redDark);
      arm.position.set(side * 1.16, -0.35, 0);
      arm.rotation.z = -side * 0.14;
      bust.add(arm);
    });

    bust.add(new THREE.HemisphereLight(0x3a4556, 0x0a0c12, 0.75));
    var keyLight = new THREE.DirectionalLight(0xffffff, 1.1);
    keyLight.position.set(2.5, 4, 3.5);
    bust.add(keyLight);
    var fillLight = new THREE.DirectionalLight(0x00e5ff, 0.45);
    fillLight.position.set(-3, 0.5, 3);
    bust.add(fillLight);
    var rimLights = [];
    [[-2.5, 2.5, -3, 1.3], [3, 1, -2.5, 0.7]].forEach(function (p) {
      var light = new THREE.DirectionalLight(0x00e5ff, p[3]);
      light.position.set(p[0], p[1], p[2]);
      bust.add(light);
      rimLights.push(light);
    });

    bust.updateMatrixWorld(true);
    var metrics = new THREE.Box3().setFromObject(bust);
    var count = 140;
    var positions = new Float32Array(count * 3);
    var speeds = new Float32Array(count);
    for (var i = 0; i < count; i++) {
      var angle = Math.random() * Math.PI * 2;
      var radius = 1.15 + Math.random() * 1.3;
      positions[i * 3] = Math.cos(angle) * radius;
      positions[i * 3 + 1] = -1.2 + Math.random() * 3.6;
      positions[i * 3 + 2] = Math.sin(angle) * radius * 0.7;
      speeds[i] = 0.05 + Math.random() * 0.16;
    }
    var particleGeometry = new THREE.BufferGeometry();
    particleGeometry.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    var particles = new THREE.Points(particleGeometry, new THREE.PointsMaterial({ size: 0.05, color: 0x00e5ff, transparent: true, opacity: 0.75, blending: THREE.AdditiveBlending, depthWrite: false, sizeAttenuation: true }));
    bust.add(particles);

    return { bust: bust, head: head, jawPivot: jawPivot, materials: M, eyes: eyes,
      reactor: reactor, reactorCore: core, reactorLight: reactorLight,
      particles: particles, particleSpeeds: speeds, rimLights: rimLights,
      fillLight: fillLight, metrics: metrics };
  }

  // Vertical CSS-pixel fraction (0 at top) for the reactor overlay.
  function getReactorScreenFraction() {
    // The reactor sits forward of the camera target, so use its actual view-space depth.
    var distance = FRAME.camZ - 0.63;
    var relativeY = 0.08 - FRAME.camY;
    var halfViewHeight = distance * Math.tan(THREE.MathUtils.degToRad(FRAME.fov / 2));
    return 0.5 - relativeY / (2 * halfViewHeight);
  }

  function start(canvas) {
    var renderer = new THREE.WebGLRenderer({ canvas: canvas, alpha: true, antialias: true });
    renderer.setClearColor(0x000000, 0);
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.1;
    var scene = new THREE.Scene();
    var camera = new THREE.PerspectiveCamera(FRAME.fov, 1, 0.1, 100);
    camera.position.set(0, FRAME.camY, FRAME.camZ);
    camera.lookAt(0, FRAME.camY, 0);
    var rig = buildBust();
    scene.add(rig.bust);
    var phase = 'idle';
    var colorTarget = new THREE.Color(0x00e5ff);
    var colorCurrent = colorTarget.clone();
    var tilt = { x: 0, y: 0 }, tiltTarget = { x: 0, y: 0 };
    var current = Object.assign({}, PHASES.idle);
    var clock = new THREE.Clock();
    var white = new THREE.Color(0xffffff);
    var frameId;

    function resize() {
      var w = canvas.clientWidth || window.innerWidth;
      var h = canvas.clientHeight || window.innerHeight;
      renderer.setSize(w, h, false);
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
    }
    window.addEventListener('resize', resize);
    resize();
    function animate() {
      frameId = requestAnimationFrame(animate);
      var dt = Math.min(clock.getDelta(), 0.05), t = clock.elapsedTime;
      var blend = 1 - Math.exp(-dt * 6), target = PHASES[phase] || PHASES.idle;
      Object.keys(target).forEach(function (key) { current[key] += (target[key] - current[key]) * blend; });
      var tiltBlend = 1 - Math.exp(-dt * 7);
      tilt.x += (tiltTarget.x - tilt.x) * tiltBlend;
      tilt.y += (tiltTarget.y - tilt.y) * tiltBlend;
      colorCurrent.lerp(colorTarget, 1 - Math.exp(-dt * 5));
      var sway = Math.sin(t * Math.PI * 2 * current.swayHz) * current.swayAmp;
      var look = current.look > 0.001 ? Math.sin(t * 0.9) * current.look : 0;
      rig.head.rotation.y = look + sway * 0.6;
      rig.head.rotation.x = current.nod + Math.sin(t * 1.3) * 0.015;
      rig.bust.rotation.y = tilt.x * 2.5 + sway * 0.35;
      rig.bust.rotation.x = -tilt.y * 2.5;
      rig.bust.position.y = Math.sin(t * 0.9) * 0.03;
      var envelope = Math.min(1, Math.abs(Math.sin(t * 9)) * 0.55 + Math.abs(Math.sin(t * 13.7 + 1.2)) * 0.35 + Math.abs(Math.sin(t * 5)) * 0.30);
      var jawTarget = current.jaw > 0.01 ? envelope * 0.20 * current.jaw : 0;
      rig.jawPivot.rotation.x += (jawTarget - rig.jawPivot.rotation.x) * (1 - Math.exp(-dt * 14));
      var eyeIntensity = current.eye * (0.92 + 0.08 * Math.sin(t * 2.4));
      if (phase === 'speaking') eyeIntensity *= 0.8 + 0.2 * Math.abs(Math.sin(t * 11));
      rig.materials.eye.color.copy(colorCurrent).lerp(white, 0.55).multiplyScalar(0.55 + eyeIntensity * 0.75);
      var reactorIntensity = current.react * (0.82 + 0.25 * Math.sin(t * (2 + current.react)));
      rig.reactorCore.material.color.copy(colorCurrent).multiplyScalar(1.1 * reactorIntensity);
      rig.reactorLight.color.copy(colorCurrent);
      rig.reactorLight.intensity = 1.1 * reactorIntensity;
      rig.rimLights.forEach(function (light) { light.color.copy(colorCurrent); });
      rig.fillLight.color.copy(colorCurrent);
      rig.materials.wire.color.copy(colorCurrent);
      var attr = rig.particles.geometry.attributes.position, arr = attr.array;
      for (var i = 0; i < rig.particleSpeeds.length; i++) {
        arr[i * 3 + 1] += rig.particleSpeeds[i] * dt;
        if (arr[i * 3 + 1] > 2.4) arr[i * 3 + 1] = -1.2;
      }
      attr.needsUpdate = true;
      rig.particles.rotation.y = t * 0.05;
      rig.particles.material.color.copy(colorCurrent);
      renderer.render(scene, camera);
    }
    animate();

    var embedded = false;
    try {
      if (window.PapyAvatar && window.PapyAvatar.postMessage) {
        window.PapyAvatar.postMessage('ready');
        embedded = true;
      }
    } catch (_) {}
    var api = window.PJ = {
      setPhase: function (value) { if (PHASES[value]) phase = value; },
      setColor: function (hex) { try { colorTarget.set(hex); } catch (_) {} },
      setTilt: function (x, y) { tiltTarget.x = +x || 0; tiltTarget.y = +y || 0; },
      getState: function () { return phase; },
      getReactorScreenFraction: getReactorScreenFraction,
      dispose: function () {
        cancelAnimationFrame(frameId);
        window.removeEventListener('resize', resize);
        renderer.dispose();
        rig.bust.traverse(function (obj) {
          if (obj.geometry) obj.geometry.dispose();
          if (obj.material) (Array.isArray(obj.material) ? obj.material : [obj.material]).forEach(function (m) { m.dispose(); });
        });
      }
    };

    if (!embedded) {
      var hint = document.getElementById('hint');
      if (hint) hint.style.opacity = '1';
      var dragging = false, lastX = 0, lastY = 0;
      var order = ['idle', 'listening', 'thinking', 'executing', 'speaking'], index = 0;
      setInterval(function () { index = (index + 1) % order.length; phase = order[index]; }, 3200);
      setInterval(function () {
        if (!dragging) { tiltTarget.x = Math.sin(Date.now() / 2800) * 0.12; tiltTarget.y = Math.cos(Date.now() / 3600) * 0.06; }
      }, 80);
      canvas.addEventListener('pointerdown', function (event) {
        dragging = true; lastX = event.clientX; lastY = event.clientY;
        if (canvas.setPointerCapture) canvas.setPointerCapture(event.pointerId);
      });
      canvas.addEventListener('pointermove', function (event) {
        if (!dragging) return;
        tiltTarget.x = Math.max(-0.35, Math.min(0.35, tiltTarget.x + (event.clientX - lastX) * 0.004));
        tiltTarget.y = Math.max(-0.3, Math.min(0.3, tiltTarget.y + (event.clientY - lastY) * 0.004));
        lastX = event.clientX; lastY = event.clientY;
      });
      ['pointerup', 'pointercancel', 'lostpointercapture'].forEach(function (name) {
        canvas.addEventListener(name, function () { dragging = false; });
      });
    }
    return api;
  }

  return { FRAME: FRAME, PHASES: PHASES, buildBust: buildBust,
    start: start, getReactorScreenFraction: getReactorScreenFraction };
});
