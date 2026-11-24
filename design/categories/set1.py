from gen_b import *
o = {}
o['climatisation-chauffage'] = card("#EEF6FE", "#DDECFB", f'''
<rect x="86" y="132" width="340" height="132" rx="26" fill="#FFFFFF"/><rect x="86" y="226" width="340" height="38" rx="0" fill="#E3E7EC"/>
<rect x="86" y="226" width="340" height="38" rx="18" fill="#E3E7EC"/><rect x="110" y="236" width="292" height="8" rx="4" fill="{STD}"/><rect x="110" y="250" width="292" height="6" rx="3" fill="{ST}"/>
<circle cx="390" cy="166" r="9" fill="#2ECC71"/><rect x="110" y="156" width="120" height="10" rx="5" fill="#E3E7EC"/>
<g stroke="{W}" stroke-width="12" stroke-linecap="round" fill="none"><path d="M180 292 Q168 330 186 368"/><path d="M256 292 Q244 336 262 384"/><path d="M332 292 Q320 330 338 368"/></g>
''')
o['menage-nettoyage'] = card("#F6F0FE", "#EBDFFC", f'''
<path d="M206 120 L300 120 L300 166 L206 166 Z" fill="{STD}"/><path d="M300 128 L356 128 Q370 128 370 142 L370 150 L300 156 Z" fill="{ST}"/>
<rect x="232" y="160" width="44" height="40" fill="{R}"/><rect x="220" y="96" width="70" height="30" rx="10" fill="{R}"/>
<path d="M180 210 Q180 194 200 194 L308 194 Q328 194 328 210 L340 400 Q340 424 316 424 L192 424 Q168 424 168 400 Z" fill="{R}"/>
<path d="M290 194 L308 194 Q328 194 328 210 L340 400 Q340 424 316 424 L300 424 Q316 420 316 400 Z" fill="{RD}"/>
<rect x="196" y="260" width="116" height="96" rx="14" fill="#FFFFFF"/>{house(254, 300, 2, R)}
<rect x="190" y="214" width="14" height="150" rx="7" fill="{RL}" opacity=".7"/>
<g fill="#A97CF0"><path d="M410 160 L418 182 L440 190 L418 198 L410 220 L402 198 L380 190 L402 182 Z"/><path d="M118 230 L124 246 L140 252 L124 258 L118 274 L112 258 L96 252 L112 246 Z"/><path d="M402 270 L406 280 L416 284 L406 288 L402 298 L398 288 L388 284 L398 280 Z"/></g>''')
o['reparation-bricolage'] = card("#FFF4EC", "#FDE5D2", f'''
<g transform="rotate(38 256 256)"><rect x="238" y="170" width="36" height="250" rx="18" fill="#C98B5E"/><rect x="258" y="170" width="16" height="250" rx="8" fill="#A9703F"/>
<rect x="168" y="112" width="176" height="76" rx="16" fill="{STD}"/><rect x="168" y="112" width="176" height="30" rx="14" fill="{ST}"/><rect x="306" y="112" width="38" height="76" rx="10" fill="#6F7884"/></g>
<g transform="rotate(-40 256 256)"><rect x="244" y="96" width="24" height="170" rx="6" fill="{ST}"/><rect x="250" y="96" width="8" height="170" fill="{STL}"/><path d="M244 96 L268 96 L262 74 L250 74 Z" fill="{STD}"/>
<rect x="226" y="262" width="60" height="150" rx="26" fill="{R}"/><rect x="262" y="262" width="24" height="150" rx="12" fill="{RD}"/><rect x="236" y="290" width="40" height="8" rx="4" fill="{RL}"/></g>''')
o['peinture-decoration'] = card("#FFF0F5", "#FCDDE8", f'''
<path d="M92 300 Q140 260 200 300 Q262 342 320 300 Q380 258 430 300 L430 370 Q380 330 320 372 Q262 414 200 372 Q140 330 92 370 Z" fill="{R}" opacity=".9"/>
<rect x="120" y="96" width="250" height="92" rx="30" fill="{R}"/><rect x="120" y="150" width="250" height="38" rx="19" fill="{RD}"/><rect x="140" y="108" width="150" height="12" rx="6" fill="{RL}"/>
<path d="M370 142 L404 142 Q420 142 420 158 L420 214 Q420 230 404 230 L270 230 L270 270" fill="none" stroke="{STD}" stroke-width="16" stroke-linejoin="round"/>
<rect x="250" y="262" width="40" height="150" rx="18" fill="#2E3742"/><rect x="258" y="276" width="10" height="120" rx="5" fill="#4A5562"/>''')
o['menuiserie'] = card("#FFF6EA", "#FCE8CC", f'''
<rect x="70" y="330" width="372" height="70" rx="12" fill="#D9A066"/><rect x="70" y="372" width="372" height="28" rx="10" fill="#B57B42"/>
<path d="M110 350 Q180 344 250 352 M290 346 Q350 342 410 352" stroke="#B57B42" stroke-width="5" fill="none"/>
<g transform="translate(256 256) scale(.85) translate(-300 -236) rotate(-20 256 230)"><path d="M150 190 L400 190 L400 262 L150 236 Z" fill="{ST}"/><path d="M150 236 L400 262 L400 250 L150 226 Z" fill="{STD}"/>
<path d="M160 236 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -8 l10 10 l10 -6" fill="{STD}"/>
<rect x="160" y="198" width="200" height="10" rx="5" fill="{STL}"/>
<path d="M386 170 L470 170 Q490 170 490 190 L490 260 Q490 280 470 280 L386 280 Z" fill="{R}"/><rect x="420" y="200" width="44" height="50" rx="14" fill="#FFF6EA"/></g>''')
o['serrurerie'] = card("#FFF8E6", "#FFEFC2", f'''
<path d="M170 210 L170 160 Q170 90 240 90 Q310 90 310 160 L310 210" fill="none" stroke="{STD}" stroke-width="30"/>
<path d="M170 210 L170 160 Q170 90 240 90" fill="none" stroke="{ST}" stroke-width="12"/>
<rect x="120" y="200" width="240" height="190" rx="34" fill="{R}"/><rect x="300" y="200" width="60" height="190" rx="30" fill="{RD}"/><rect x="138" y="214" width="16" height="150" rx="8" fill="{RL}"/>
<circle cx="240" cy="280" r="24" fill="#7A0A0E"/><rect x="230" y="290" width="20" height="50" rx="8" fill="#7A0A0E"/>
<g transform="rotate(-30 380 330)"><circle cx="380" cy="270" r="44" fill="#F5B700"/><circle cx="380" cy="270" r="18" fill="#FFF8E6"/>
<rect x="368" y="306" width="24" height="120" rx="6" fill="#F5B700"/><rect x="392" y="372" width="26" height="16" fill="#F5B700"/><rect x="392" y="400" width="20" height="16" fill="#F5B700"/>
<circle cx="366" cy="252" r="10" fill="#FFE07A"/></g>''')
o['jardinage'] = card("#EEFAF0", "#D8F2DD", f'''
<path d="M256 250 Q190 170 210 96 Q276 150 256 250 Z" fill="#2EAD57"/><path d="M256 250 Q232 170 210 96 Q276 150 256 250 Z" fill="#45C96F"/>
<path d="M256 260 Q340 200 400 220 Q350 290 256 260 Z" fill="#2EAD57"/><path d="M256 260 Q120 210 96 250 Q160 300 256 260 Z" fill="#45C96F"/>
<path d="M256 250 L256 300" stroke="#2EAD57" stroke-width="12"/>
<path d="M156 290 L356 290 L332 420 Q328 436 312 436 L200 436 Q184 436 180 420 Z" fill="{R}"/><path d="M300 290 L356 290 L332 420 Q328 436 312 436 L296 436 Q312 430 314 412 Z" fill="{RD}"/>
<rect x="140" y="278" width="232" height="40" rx="12" fill="{R}"/><rect x="140" y="304" width="232" height="14" rx="6" fill="{RD}"/>{house(256, 362, 2)}''')
o['demenagement'] = card("#FFF6EA", "#FCE8CC", f'''
<rect x="92" y="262" width="190" height="160" rx="10" fill="#D9A066"/><rect x="92" y="262" width="190" height="34" fill="#C98B5E"/><rect x="170" y="262" width="34" height="160" fill="{R}"/><rect x="170" y="262" width="34" height="34" fill="{RD}"/>
<rect x="262" y="212" width="160" height="210" rx="10" fill="#E8B57E"/><rect x="262" y="212" width="160" height="34" fill="#D9A066"/><rect x="326" y="212" width="32" height="210" fill="{R}"/><rect x="326" y="212" width="32" height="34" fill="{RD}"/>
<rect x="150" y="126" width="170" height="140" rx="10" fill="#E8B57E"/><rect x="150" y="126" width="170" height="30" fill="#D9A066"/><rect x="220" y="126" width="30" height="140" fill="{R}"/><rect x="220" y="126" width="30" height="30" fill="{RD}"/>
<rect x="282" y="300" width="40" height="40" rx="6" fill="#FFFFFF"/>{house(302, 318, 1.2, R)}''')
o['transport-livraison'] = card("#EEF2FE", "#DDE4FB", f'''<g transform="translate(256 256) scale(.88) translate(-270 -256)">
<path d="M60 160 Q60 140 80 140 L300 140 Q320 140 320 160 L320 360 L60 360 Z" fill="{R}"/><path d="M60 320 L320 320 L320 360 L60 360 Z" fill="{RD}"/>
<rect x="76" y="150" width="230" height="14" rx="7" fill="{RL}" opacity=".7"/>
<path d="M320 200 L400 200 Q416 200 426 214 L456 262 Q462 272 462 284 L462 360 L320 360 Z" fill="#FFFFFF"/><path d="M320 320 L462 320 L462 360 L320 360 Z" fill="#E3E7EC"/>
<path d="M346 220 L398 220 L426 270 L346 270 Z" fill="#CFE8FA"/>
<rect x="130" y="206" width="120" height="70" rx="12" fill="#FFFFFF"/>{house(190, 232, 2, R)}
<circle cx="136" cy="364" r="40" fill="#2E3742"/><circle cx="136" cy="364" r="17" fill="{ST}"/><circle cx="384" cy="364" r="40" fill="#2E3742"/><circle cx="384" cy="364" r="17" fill="{ST}"/>
<rect x="452" y="300" width="16" height="14" rx="4" fill="#FFE27A"/></g>''')
for k, v in o.items(): open(f'{k}.svg', 'w').write(v)
print(len(o))
