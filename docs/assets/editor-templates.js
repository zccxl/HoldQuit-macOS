// Expand the compact time / value / easing triples into standard effect.json tracks.
function track(property, ...keyframes) {
  const frames = keyframes.map(([time, value, easing = 'linear']) => ({time, value, easing}));
  return {property, frames};
}

const pulse = {
  schemaVersion: 1, id: 'pulse', name: 'Pulse', nameZh: '脉冲', color: '#9A86FF', speed: 1, intensity: 1,
  hold: [
    {type: 'icon', scale: [1, .8], tracks: [
      track('scale', [0, 1, 'easeOut'], [.28, .62, 'easeInOut'], [.65, 1.18, 'easeIn'], [1, .8])
    ]},
    {type: 'progressRing', radius: .85, width: .04},
    {type: 'orbits', radius: 1.13, count: 4},
    {type: 'sparks', count: 62}
  ],
  burstDuration: .65,
  burst: [{type: 'icon', scale: [.8, .05], opacity: [1, 0]}, {type: 'wave', count: 3}, {type: 'sparks', count: 75}]
};

const radar = {
  schemaVersion: 1, id: 'radar', name: 'Radar Echo', nameZh: '雷达回波', color: '#52FF98', speed: 1.4, intensity: .9,
  hold: [
    {type: 'glow', radius: 1.35},
    {type: 'icon', scale: [1, .58], tracks: [
      track('scale', [0, 1, 'easeOut'], [.35, .56], [.65, .56, 'easeInOut'], [.8, .71, 'easeOut'], [1, .58])
    ]},
    {type: 'progressRing', radius: .64, width: .012, tracks: [track('progress', [0, 1], [1, 1])]},
    {type: 'progressRing', radius: .93, width: .018},
    {type: 'segments', count: 48, radius: 1.18, width: .025},
    {type: 'orbits', count: 1, radius: 1.13}
  ],
  burstDuration: .8,
  burst: [
    {type: 'icon', scale: [.58, 0], opacity: [1, 0], tracks: [
      track('scale', [0, .58, 'easeIn'], [.19, .12, 'easeOut'], [.37, 0], [1, 0])
    ]},
    {type: 'wave', count: 3, tracks: [track('progress', [0, 0], [.19, .12], [1, .89])]},
    {type: 'orbits', count: 1, radius: 1.13, tracks: [
      track('radius', [0, 1.13, 'easeIn'], [.3, .14, 'easeOut'], [.69, 1.46], [1, 1.5])
    ]}
  ]
};

const eclipse = {
  schemaVersion: 1, id: 'eclipse', name: 'Total Eclipse', nameZh: '日全食', color: '#FFAA43', speed: .8, intensity: 1.25,
  hold: [
    {type: 'icon', scale: [1, .12], opacity: [1, 0], tracks: [
      track('opacity', [0, 1], [.28, 1, 'easeInOut'], [.65, .15, 'easeOut'], [.88, 0], [1, 0]),
      track('scale', [0, 1, 'easeIn'], [.65, .84, 'easeInOut'], [1, .12])
    ]},
    {type: 'sparks', count: 100},
    {type: 'progressRing', radius: .86, width: .11, tracks: [
      track('progress', [0, .04, 'easeOut'], [.65, .96], [1, 1]),
      track('width', [0, .015, 'easeIn'], [.65, .17, 'easeOut'], [.91, .025], [1, .055]),
      track('radius', [0, 1.4, 'easeOut'], [.65, .87], [.9, .82, 'easeIn'], [1, .7])
    ]}
  ],
  burstDuration: .75,
  burst: [
    {type: 'progressRing', radius: .7, width: .055, tracks: [
      track('progress', [0, 1], [.32, 1, 'easeIn'], [.63, 0], [1, 0]),
      track('radius', [0, .7, 'easeIn'], [.19, .18], [.28, .1], [1, .1]),
      track('width', [0, .055], [.19, .14, 'easeOut'], [.45, .005], [1, .005])
    ]},
    {type: 'wave', count: 1, tracks: [track('progress', [0, 0], [.26, 0, 'easeOut'], [1, 1])]},
    {type: 'sparks', count: 105, tracks: [track('progress', [0, 1, 'step'], [.26, 0], [1, 1])]}
  ]
};

const rewind = {
  schemaVersion: 1, id: 'rewind', name: 'Tape Rewind', nameZh: '磁带倒带', color: '#FF63CE', speed: 1.15, intensity: 1.05,
  hold: [
    {type: 'preset', style: 'crt', tracks: [
      track('progress', [0, 0, 'easeOut'], [.34, .94, 'easeInOut'], [.57, .2, 'step'], [.65, .72, 'step'], [.76, .53], [1, 1])
    ]},
    {type: 'progressBar', width: .105, tracks: [
      track('progress', [0, .03, 'easeOut'], [.34, .94, 'easeInOut'], [.57, .2, 'step'], [.65, .72, 'step'], [.76, .53], [1, 1]),
      track('width', [0, .045], [.34, .08, 'step'], [.48, .16, 'step'], [.65, .11], [1, .06])
    ]}
  ],
  burstDuration: .7,
  burst: [
    {type: 'preset', style: 'crt', tracks: [
      track('progress', [0, 0, 'easeOut'], [.19, .36, 'step'], [.31, .18, 'easeOut'], [.56, .59], [1, 1])
    ]},
    {type: 'progressBar', width: .06, tracks: [
      track('progress', [0, 1, 'easeOut'], [.19, .1, 'step'], [.31, .53, 'easeOut'], [.53, 0], [1, 0]),
      track('width', [0, .06], [.31, .09], [.53, .005], [1, .005])
    ]}
  ]
};

const tide = {
  schemaVersion: 1, id: 'tide', name: 'Rip Tide', nameZh: '潮汐回涌', color: '#39D6FF', speed: .85, intensity: 1.1,
  hold: [
    {type: 'preset', style: 'flood', tracks: [
      track('progress', [0, 0, 'easeOut'], [.36, .68, 'easeInOut'], [.65, .38, 'easeInOut'], [1, 1])
    ]},
    {type: 'orbits', count: 2, radius: .91, tracks: [
      track('radius', [0, .71, 'easeOut'], [.36, 1.25, 'easeInOut'], [.65, .84, 'easeOut'], [1, 1.23])
    ]},
    {type: 'orbits', count: 2, radius: 1.1, tracks: [
      track('progress', [0, 1], [1, 0]),
      track('radius', [0, 1.18, 'easeOut'], [.36, .78, 'easeInOut'], [.65, 1.17, 'easeIn'], [1, .75])
    ]}
  ],
  burstDuration: .9,
  burst: [
    {type: 'preset', style: 'flood', tracks: [
      track('progress', [0, 0, 'easeOut'], [.19, .28], [.52, .47, 'easeIn'], [1, 1])
    ]},
    {type: 'wave', count: 2, tracks: [track('progress', [0, 0], [.41, 0, 'easeOut'], [1, 1])]}
  ]
};

const iris = {
  schemaVersion: 1, id: 'iris', name: 'Shutter Cut', nameZh: '快门斩', color: '#FF514F', speed: 1.25, intensity: .95,
  hold: [
    {type: 'preset', style: 'slash', tracks: [
      track('progress', [0, 0, 'easeIn'], [.4, .3, 'easeOut'], [.65, .87], [1, 1])
    ]},
    {type: 'segments', count: 8, radius: .83, width: .125, tracks: [
      track('radius', [0, 1.44, 'step'], [.23, 1.25, 'step'], [.43, 1.06, 'step'], [.65, .88, 'step'], [.88, .72], [1, .69]),
      track('width', [0, .06, 'easeIn'], [.65, .14, 'easeOut'], [1, .2])
    ]},
    {type: 'segments', count: 8, radius: 1.28, width: .025, tracks: [
      track('progress', [0, 1], [1, 0]),
      track('radius', [0, .69, 'easeOut'], [.65, 1.25], [1, 1.38])
    ]}
  ],
  burstDuration: .6,
  burst: [
    {type: 'preset', style: 'slash', tracks: [
      track('progress', [0, 0], [.19, .13, 'easeOut'], [.45, .45, 'easeIn'], [1, 1])
    ]},
    {type: 'segments', count: 8, radius: .69, width: .2, tracks: [
      track('progress', [0, 1], [.48, 1], [.83, 0], [1, 0]),
      track('radius', [0, .69, 'easeIn'], [.19, .41, 'easeOut'], [.58, 1.48], [1, 1.5]),
      track('width', [0, .2, 'easeOut'], [.19, .09], [.58, .02], [1, .005])
    ]}
  ]
};

const encore = {
  schemaVersion: 1, id: 'encore', name: 'Double Firework', nameZh: '双响礼花', color: '#FF7750', speed: .95, intensity: 1.05,
  hold: [
    {type: 'preset', style: 'fuse', tracks: [
      track('progress', [0, 0, 'easeOut'], [.36, .46], [.65, .57, 'easeIn'], [1, 1])
    ]},
    {type: 'sparks', count: 92, tracks: [
      track('progress', [0, 0], [.33, .85], [.53, .08], [.65, .66], [1, 1])
    ]}
  ],
  burstDuration: 1.05,
  burst: [
    {type: 'preset', style: 'fuse', tracks: [
      track('progress', [0, 0, 'easeOut'], [.19, .49], [.49, 1], [1, 1])
    ]},
    {type: 'wave', count: 2, tracks: [track('progress', [0, 0], [.42, 0, 'easeOut'], [1, 1])]},
    {type: 'sparks', count: 135, tracks: [track('progress', [0, 1, 'step'], [.42, 0], [1, 1])]},
    {type: 'orbits', count: 8, radius: 1.32, tracks: [
      track('radius', [0, .12], [.42, .12, 'easeOut'], [.85, 1.46], [1, 1.5]),
      track('progress', [0, 0], [.42, 0], [1, 1])
    ]}
  ]
};

export const editorTemplates = [pulse, radar, eclipse, rewind, tide, iris, encore];
