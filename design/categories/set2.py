from gen_b import *
o = {}
o['informatique'] = card("#EEF6FE", "#DDECFB", f'''
<rect x="110" y="120" width="292" height="196" rx="18" fill="#2E3742"/><rect x="126" y="136" width="260" height="164" rx="8" fill="#FFFFFF"/>
<rect x="126" y="136" width="260" height="30" fill="{R}"/><circle cx="144" cy="151" r="6" fill="#FFFFFF"/><circle cx="162" cy="151" r="6" fill="#FFFFFF" opacity=".7"/>
{house(256, 214, 3, R)}
<rect x="150" y="268" width="80" height="10" rx="5" fill="#E3E7EC"/><rect x="282" y="268" width="80" height="10" rx="5" fill="#E3E7EC"/>
<path d="M70 330 L442 330 L420 370 Q414 380 400 380 L112 380 Q98 380 92 370 Z" fill="{ST}"/><path d="M70 330 L442 330 L438 340 L74 340 Z" fill="{STL}"/>
<rect x="220" y="334" width="72" height="12" rx="6" fill="{STD}"/>''')
o['electromenager'] = card("#F3F5F8", "#E3E8EE", f'''
<rect x="136" y="96" width="240" height="320" rx="26" fill="#FFFFFF"/><rect x="330" y="96" width="46" height="320" rx="20" fill="#E3E7EC"/>
<rect x="136" y="96" width="240" height="64" rx="26" fill="#E3E7EC"/><rect x="136" y="140" width="240" height="20" fill="#E3E7EC"/>
<rect x="160" y="116" width="70" height="20" rx="8" fill="{STD}"/><circle cx="300" cy="126" r="14" fill="{R}"/><circle cx="340" cy="126" r="10" fill="{STD}"/>
<circle cx="256" cy="290" r="92" fill="{ST}"/><circle cx="256" cy="290" r="72" fill="#CFE8FA"/>
<path d="M190 300 Q222 270 256 300 Q290 330 322 300 L322 330 Q290 362 256 334 Q222 306 190 332 Z" fill="{W}" opacity=".85"/>
<ellipse cx="226" cy="258" rx="14" ry="24" fill="#FFFFFF" opacity=".7" transform="rotate(30 226 258)"/>''')
o['beaute-bien-etre'] = card("#FFF0F5", "#FCDDE8", f'''
<rect x="214" y="90" width="64" height="40" rx="10" fill="{STD}"/><rect x="226" y="70" width="40" height="28" rx="8" fill="{ST}"/>
<path d="M186 140 Q186 124 202 124 L290 124 Q306 124 306 140 L318 400 Q318 422 296 422 L196 422 Q174 422 174 400 Z" fill="#F7A8C4"/>
<path d="M270 124 L290 124 Q306 124 306 140 L318 400 Q318 422 296 422 L282 422 Q298 416 298 396 Z" fill="#EC86AC"/>
<rect x="194" y="220" width="104" height="110" rx="14" fill="#FFFFFF"/>
<path d="M246 262 Q222 236 232 226 Q246 216 246 238 Q246 216 260 226 Q270 236 246 262 Z" fill="{R}" transform="translate(0 30)"/>
<rect x="196" y="144" width="12" height="230" rx="6" fill="#FFFFFF" opacity=".5"/>
<path d="M356 300 Q330 240 380 210 Q420 250 356 300 Z" fill="#45C96F"/><path d="M356 300 L382 220" stroke="#2EAD57" stroke-width="6"/>
<path d="M140 330 Q120 280 160 256 Q186 300 140 330 Z" fill="#45C96F"/>''')
o['photo-evenements'] = card("#F4F0FE", "#E5DCFB", f'''
<rect x="196" y="112" width="120" height="44" rx="12" fill="#4A5562"/>
<rect x="90" y="144" width="332" height="226" rx="32" fill="#2E3742"/><rect x="90" y="144" width="332" height="56" rx="28" fill="{R}"/><rect x="90" y="180" width="332" height="20" fill="{R}"/>
<rect x="110" y="160" width="40" height="22" rx="6" fill="{RL}"/>
<circle cx="256" cy="282" r="86" fill="#4A5562"/><circle cx="256" cy="282" r="64" fill="#1C232B"/><circle cx="256" cy="282" r="40" fill="#3B6FB6"/>
<circle cx="238" cy="264" r="14" fill="#FFFFFF" opacity=".75"/><circle cx="380" cy="230" r="12" fill="#FFE27A"/>''')
o['cours-formation'] = card("#FFF8E6", "#FFEFC2", f'''
<rect x="110" y="340" width="292" height="56" rx="10" fill="#3B6FB6"/><rect x="128" y="352" width="256" height="32" rx="4" fill="#FFFFFF"/>
<rect x="130" y="284" width="270" height="56" rx="10" fill="#2EAD57"/><rect x="146" y="296" width="238" height="32" rx="4" fill="#FFFFFF"/>
<rect x="120" y="228" width="280" height="56" rx="10" fill="{R}"/><rect x="136" y="240" width="248" height="32" rx="4" fill="#FFFFFF"/>
<path d="M256 90 L420 150 L256 210 L92 150 Z" fill="#2E3742"/><path d="M168 178 L168 222 Q256 260 344 222 L344 178 L256 210 Z" fill="#1C232B"/>
<path d="M420 150 L420 220" stroke="#F5B700" stroke-width="8"/><circle cx="420" cy="226" r="12" fill="#F5B700"/>''')
o['services-automobiles'] = card("#FEF0F0", "#FCDCDC", f'''
<path d="M120 260 L156 172 Q166 150 190 150 L322 150 Q346 150 356 172 L392 260 Z" fill="{RD}"/>
<path d="M164 252 L188 184 Q194 170 210 170 L302 170 Q318 170 324 184 L348 252 Z" fill="#CFE8FA"/>
<rect x="96" y="250" width="320" height="110" rx="34" fill="{R}"/><rect x="96" y="320" width="320" height="40" rx="20" fill="{RD}"/>
<circle cx="156" cy="296" r="22" fill="#FFE27A"/><circle cx="356" cy="296" r="22" fill="#FFE27A"/>
<rect x="208" y="284" width="96" height="26" rx="8" fill="#2E3742"/>
<rect x="116" y="350" width="56" height="54" rx="12" fill="#2E3742"/><rect x="340" y="350" width="56" height="54" rx="12" fill="#2E3742"/>
<g transform="rotate(40 380 150)"><rect x="368" y="110" width="24" height="120" rx="10" fill="{ST}"/><path d="M356 110 Q356 76 380 70 Q404 76 404 110 Q404 128 380 130 Q356 128 356 110 Z" fill="{ST}"/><rect x="370" y="64" width="20" height="32" fill="#FEF0F0"/></g>''')
o['services-domicile'] = card("#FEF0F0", "#FCDCDC", f'''
<rect x="140" y="230" width="232" height="190" rx="12" fill="#FFFFFF"/><rect x="320" y="230" width="52" height="190" fill="#E3E7EC"/>
<path d="M100 246 L256 104 L412 246 Q420 256 408 262 L104 262 Q92 256 100 246 Z" fill="{R}"/><path d="M256 104 L412 246 Q420 256 408 262 L330 262 Z" fill="{RD}"/>
<rect x="222" y="318" width="68" height="102" rx="8" fill="{R}"/><circle cx="276" cy="372" r="6" fill="#FFFFFF"/>
<rect x="164" y="290" width="40" height="40" rx="6" fill="#CFE8FA"/><rect x="308" y="290" width="40" height="40" rx="6" fill="#CFE8FA"/>
<circle cx="390" cy="380" r="44" fill="#2EAD57"/><path d="M368 380 L384 396 L414 364" fill="none" stroke="#FFFFFF" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>''')
o['travaux-renovation'] = card("#FFF6EA", "#FCE8CC", f'''
<g fill="#D9704A"><rect x="96" y="320" width="100" height="44" rx="6"/><rect x="206" y="320" width="100" height="44" rx="6"/><rect x="316" y="320" width="100" height="44" rx="6"/>
<rect x="150" y="374" width="100" height="44" rx="6"/><rect x="260" y="374" width="100" height="44" rx="6"/></g>
<g fill="#B95A38"><rect x="96" y="350" width="100" height="14" rx="6"/><rect x="206" y="350" width="100" height="14" rx="6"/><rect x="316" y="350" width="100" height="14" rx="6"/><rect x="150" y="404" width="100" height="14" rx="6"/><rect x="260" y="404" width="100" height="14" rx="6"/></g>
<path d="M136 250 Q136 120 256 120 Q376 120 376 250 Z" fill="#F5B700"/><path d="M300 128 Q376 150 376 250 L330 250 Q330 160 300 128 Z" fill="#E0A500"/>
<rect x="230" y="114" width="52" height="136" rx="14" fill="#FFD23F"/>
<rect x="110" y="244" width="292" height="34" rx="17" fill="#F5B700"/><rect x="110" y="262" width="292" height="16" rx="8" fill="#E0A500"/>
<rect x="160" y="160" width="50" height="40" rx="8" fill="#FFFFFF"/>{house(185, 176, 1.3, R)}''')
o['autres'] = card("#FEF0F0", "#FCDCDC", f'''
<path d="M196 160 L196 132 Q196 112 216 112 L296 112 Q316 112 316 132 L316 160" fill="none" stroke="{STD}" stroke-width="20"/>
<rect x="90" y="160" width="332" height="230" rx="24" fill="{R}"/><rect x="90" y="160" width="332" height="80" rx="24" fill="{RD}"/><rect x="90" y="214" width="332" height="26" fill="{RD}"/>
<rect x="226" y="222" width="60" height="40" rx="8" fill="{ST}"/><rect x="236" y="232" width="40" height="10" rx="5" fill="{STD}"/>
<rect x="110" y="178" width="120" height="10" rx="5" fill="{RL}" opacity=".7"/>{house(256, 318, 2.4)}''')
for k, v in o.items(): open(f'{k}.svg', 'w').write(v)
