extends RefCounted
## АВТОМАТИЧНО ГЕНЕРИРАН от models/src/build_trucks.py – не редактирай на ръка.
## Геометрия на моделите влекачи в координатите на камиона (+Z напред, земята е на y = -0.785).
##   wheels: [z, управляемо, задвижващо]; shapes: [размер, център]; lamps: фарове;
##   blink: [[преден мигач център, размер], [заден ...]] за лявата страна (дясната е огледална)

const MODELS := {
	"titan": {
		"glb": "res://models/trucks/titan.glb",
		"wheels": [[2.500, true, false], [-1.600, false, true], [-2.900, false, true]],
		"shapes": [[Vector3(2.450, 2.670, 2.400), Vector3(0.000, 1.850, 2.420)], [Vector3(2.480, 0.720, 0.300), Vector3(0.000, 0.170, 3.720)], [Vector3(2.200, 0.600, 4.770), Vector3(0.000, 0.050, -1.165)]],
		"lamps": [Vector3(-0.950, 0.745, 3.800), Vector3(0.950, 0.745, 3.800)],
		"blink": [[Vector3(1.208, 1.522, 3.532), Vector3(0.110, 0.170, 0.250)], [Vector3(0.940, 0.835, -3.632), Vector3(0.120, 0.150, 0.020)]],
		"rear": -3.630,
		"front": 3.820,
		"top": 3.970,
	},
	"aero": {
		"glb": "res://models/trucks/aero.glb",
		"wheels": [[2.500, true, false], [-2.300, false, true]],
		"shapes": [[Vector3(2.450, 2.660, 2.400), Vector3(0.000, 1.845, 2.420)], [Vector3(2.480, 0.720, 0.360), Vector3(0.000, 0.170, 3.750)], [Vector3(2.200, 0.600, 4.420), Vector3(0.000, 0.050, -0.990)]],
		"lamps": [Vector3(-0.800, 0.735, 3.704), Vector3(0.800, 0.735, 3.704)],
		"blink": [[Vector3(1.010, 1.505, 3.643), Vector3(0.090, 0.060, 0.040)], [Vector3(0.940, 0.835, -3.282), Vector3(0.120, 0.150, 0.020)]],
		"rear": -3.280,
		"front": 3.880,
		"top": 3.960,
	},
	"hauler": {
		"glb": "res://models/trucks/hauler.glb",
		"wheels": [[5.000, true, false], [-1.600, false, true], [-2.900, false, true]],
		"shapes": [[Vector3(2.450, 2.670, 2.950), Vector3(0.000, 1.850, 2.075)], [Vector3(2.600, 1.750, 2.850), Vector3(0.000, 0.690, 4.985)], [Vector3(2.200, 0.600, 4.150), Vector3(0.000, 0.050, -1.475)]],
		"lamps": [Vector3(-1.060, 0.405, 6.050), Vector3(1.060, 0.405, 6.050)],
		"blink": [[Vector3(1.236, 1.170, 5.730), Vector3(0.060, 0.120, 0.160)], [Vector3(0.940, 0.835, -3.632), Vector3(0.120, 0.150, 0.020)]],
		"rear": -3.630,
		"front": 6.330,
		"top": 3.970,
	},
	"klasik": {
		"glb": "res://models/trucks/klasik.glb",
		"wheels": [[2.500, true, false], [-2.300, false, true]],
		"shapes": [[Vector3(2.450, 2.060, 2.400), Vector3(0.000, 1.545, 2.420)], [Vector3(2.480, 0.720, 0.400), Vector3(0.000, 0.170, 3.770)], [Vector3(2.200, 0.600, 4.420), Vector3(0.000, 0.050, -0.990)]],
		"lamps": [Vector3(-0.890, 0.815, 3.820), Vector3(0.890, 0.815, 3.820)],
		"blink": [[Vector3(0.900, 1.800, 3.665), Vector3(0.160, 0.080, 0.040)], [Vector3(0.940, 0.835, -3.282), Vector3(0.120, 0.150, 0.020)]],
		"rear": -3.280,
		"front": 3.920,
		"top": 3.360,
	},
	"heavy": {
		"glb": "res://models/trucks/heavy.glb",
		"wheels": [[2.500, true, false], [-1.600, false, true], [-2.900, false, true]],
		"shapes": [[Vector3(2.450, 2.280, 2.400), Vector3(0.000, 1.655, 2.420)], [Vector3(2.480, 0.720, 0.580), Vector3(0.000, 0.170, 3.860)], [Vector3(2.200, 0.600, 4.770), Vector3(0.000, 0.050, -1.165)]],
		"lamps": [Vector3(-0.950, 0.745, 3.850), Vector3(0.950, 0.745, 3.850)],
		"blink": [[Vector3(1.208, 1.522, 3.532), Vector3(0.110, 0.170, 0.250)], [Vector3(0.940, 0.835, -3.632), Vector3(0.120, 0.150, 0.020)]],
		"rear": -3.630,
		"front": 4.100,
		"top": 3.580,
	},
	"pirin": {
		"glb": "res://models/trucks/pirin.glb",
		"wheels": [[2.500, true, false], [-2.300, false, true]],
		"shapes": [[Vector3(2.450, 2.670, 2.400), Vector3(0.000, 1.850, 2.420)], [Vector3(2.480, 0.720, 0.340), Vector3(0.000, 0.170, 3.740)], [Vector3(2.200, 0.600, 4.420), Vector3(0.000, 0.050, -0.990)]],
		"lamps": [Vector3(-0.820, 0.875, 3.693), Vector3(0.820, 0.875, 3.693)],
		"blink": [[Vector3(1.013, 1.645, 3.633), Vector3(0.090, 0.060, 0.040)], [Vector3(0.940, 0.835, -3.282), Vector3(0.120, 0.150, 0.020)]],
		"rear": -3.280,
		"front": 3.860,
		"top": 3.970,
	},
}
