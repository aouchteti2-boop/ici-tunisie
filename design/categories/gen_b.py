R="#F2B705"; RD="#C99400"; RL="#FFD84D"; ST="#B8C0CA"; STL="#E3E7EC"; STD="#8E98A4"; W="#3B9BF0"; WL="#BFE0FF"
def card(bg, deco, inner):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
<rect width="512" height="512" rx="112" fill="{bg}"/>
<circle cx="256" cy="246" r="178" fill="{deco}"/>
<ellipse cx="256" cy="440" rx="160" ry="18" fill="#0B1B2B" opacity=".09"/>
{inner}
</svg>'''
def drop(x, y, s=1):
    return (f'<path d="M{x} {y-22*s} Q{x+18*s} {y+4*s} {x+16*s} {y+12*s} A{17*s} {17*s} 0 0 1 {x-16*s} {y+12*s} Q{x-18*s} {y+4*s} {x} {y-22*s} Z" fill="{W}"/>'
            f'<ellipse cx="{x-6*s}" cy="{y+6*s}" rx="{4*s}" ry="{7*s}" fill="#FFFFFF" opacity=".7"/>')
house = lambda x, y, s, c="#FFFFFF": f'<path d="M{x-12*s} {y+4*s} L{x} {y-9*s} L{x+12*s} {y+4*s} L{x+12*s} {y+14*s} L{x-12*s} {y+14*s} Z" fill="{c}"/>'

out = {}
# Plomberie : robinet + clé
out['plomberie'] = card("#EEF6FE", "#DDECFB", f'''
<rect x="66" y="168" width="44" height="96" rx="12" fill="{STD}"/><rect x="74" y="176" width="10" height="80" rx="5" fill="{ST}"/>
<rect x="104" y="190" width="200" height="52" rx="10" fill="{ST}"/>
<rect x="104" y="196" width="200" height="12" fill="{STL}"/><rect x="104" y="228" width="200" height="14" fill="{STD}"/>
<path d="M292 190 L326 190 Q384 190 384 248 L384 300 L332 300 L332 252 Q332 242 322 242 L292 242 Z" fill="{ST}"/>
<path d="M300 196 L326 196 Q376 196 377 246 L377 300 L364 300 L364 250 Q362 210 326 208 L300 208 Z" fill="{STL}"/>
<rect x="320" y="294" width="76" height="24" rx="8" fill="{STD}"/>
<rect x="190" y="148" width="28" height="46" fill="{STD}"/>
<rect x="134" y="128" width="140" height="30" rx="15" fill="{R}"/><rect x="134" y="144" width="140" height="14" rx="7" fill="{RD}"/>
<rect x="146" y="132" width="60" height="6" rx="3" fill="{RL}"/>
<circle cx="204" cy="143" r="15" fill="#FFFFFF"/>
{drop(358, 356, 1.25)}{drop(358, 414, .85)}
<g transform="translate(-24 36) rotate(-24 200 372)">
<rect x="70" y="354" width="200" height="38" rx="19" fill="{R}"/><rect x="70" y="374" width="200" height="18" rx="9" fill="{RD}"/>
<rect x="84" y="360" width="90" height="7" rx="3.5" fill="{RL}"/>
<path d="M262 342 L320 342 Q342 342 342 364 L342 382 Q342 404 320 404 L262 404 Z" fill="{ST}"/>
<rect x="306" y="362" width="40" height="22" fill="#EEF6FE"/>
<rect x="268" y="346" width="40" height="8" rx="4" fill="{STL}"/>
</g>''')

# Électricité : ampoule + éclair
out['electricite'] = card("#FFF8E6", "#FFEFC2", f'''
<g fill="#FFD23F" opacity=".55"><rect x="250" y="40" width="12" height="40" rx="6"/><rect x="250" y="40" width="12" height="40" rx="6" transform="rotate(45 256 220)"/><rect x="250" y="40" width="12" height="40" rx="6" transform="rotate(-45 256 220)"/><rect x="250" y="40" width="12" height="40" rx="6" transform="rotate(90 256 220)"/><rect x="250" y="40" width="12" height="40" rx="6" transform="rotate(-90 256 220)"/></g>
<circle cx="256" cy="210" r="104" fill="#FFD23F"/>
<path d="M256 106 A104 104 0 0 1 360 210 A104 104 0 0 1 300 304 L300 300 A96 96 0 0 0 340 210 A90 90 0 0 0 256 120 Z" fill="#F5B700"/>
<ellipse cx="214" cy="164" rx="26" ry="40" fill="#FFFFFF" opacity=".55" transform="rotate(30 214 164)"/>
<path d="M210 300 L302 300 L296 330 L216 330 Z" fill="#F5B700"/>
<path d="M270 160 L228 226 L262 226 L244 290 L292 214 L258 214 L278 160 Z" fill="{R}"/>
<rect x="208" y="326" width="96" height="26" rx="8" fill="{ST}"/><rect x="212" y="350" width="88" height="22" rx="8" fill="{STD}"/>
<rect x="216" y="370" width="80" height="22" rx="8" fill="{ST}"/><path d="M232 392 L280 392 Q276 414 256 414 Q236 414 232 392 Z" fill="#4A5562"/>
<rect x="216" y="330" width="40" height="6" rx="3" fill="{STL}"/>''')

# Cafés : tasse rouge
out['cafes'] = card("#FBF2EA", "#F3E3D3", f'''
<path d="M206 158 Q186 128 210 104 Q232 82 214 56" fill="none" stroke="#D8C2AE" stroke-width="14" stroke-linecap="round"/>
<path d="M256 150 Q236 120 260 96 Q282 72 264 44" fill="none" stroke="#D8C2AE" stroke-width="14" stroke-linecap="round"/>
<path d="M306 158 Q286 128 310 104 Q332 82 314 56" fill="none" stroke="#D8C2AE" stroke-width="14" stroke-linecap="round"/>
<ellipse cx="256" cy="408" rx="176" ry="38" fill="#FFFFFF"/><ellipse cx="256" cy="414" rx="176" ry="32" fill="#E9E4DF"/><ellipse cx="256" cy="402" rx="150" ry="24" fill="#FFFFFF"/>
<path d="M354 238 Q438 228 436 300 Q434 368 348 362" fill="none" stroke="{RD}" stroke-width="30" stroke-linecap="round"/>
<path d="M138 196 L374 196 L352 362 Q346 398 312 398 L200 398 Q166 398 160 362 Z" fill="{R}"/>
<path d="M300 196 L374 196 L352 362 Q346 398 312 398 L296 398 Q324 392 330 360 Z" fill="{RD}"/>
<path d="M160 216 L178 216 L192 360 Q194 380 206 390 Q180 386 174 360 Z" fill="{RL}" opacity=".8"/>
<ellipse cx="256" cy="196" rx="118" ry="26" fill="{RD}"/><ellipse cx="256" cy="198" rx="104" ry="20" fill="#7A4A2E"/>
<path d="M256 206 Q236 186 246 180 Q256 176 256 188 Q256 176 266 180 Q276 186 256 206 Z" fill="#F2DCC8"/>
{house(256, 288, 2.2)}''')

# Lavage auto : voiture + mousse
car = f'''
{drop(130, 120, .8)}{drop(196, 84, .9)}{drop(322, 84, .9)}{drop(388, 120, .8)}
<path d="M70 360 L70 318 Q72 290 104 284 L162 276 L208 216 Q220 200 244 200 L320 200 Q344 200 358 218 L400 276 L428 284 Q450 292 450 320 L450 360 Q450 380 430 380 L90 380 Q70 380 70 360 Z" fill="{R}"/>
<path d="M70 340 L450 340 L450 360 Q450 380 430 380 L90 380 Q70 380 70 360 Z" fill="{RD}"/>
<path d="M104 292 L420 292 L420 300 L104 300 Z" fill="{RL}" opacity=".7"/>
<path d="M226 220 L190 276 L280 276 L280 220 Z" fill="#CFE8FA"/><path d="M226 220 L210 244 L244 244 L254 220 Z" fill="#FFFFFF" opacity=".6"/>
<path d="M298 220 L298 276 L380 276 L344 220 Z" fill="#CFE8FA"/>
<rect x="430" y="304" width="22" height="16" rx="6" fill="#FFE27A"/><rect x="68" y="304" width="18" height="16" rx="6" fill="#FF8A8A"/>
<rect x="300" y="300" width="26" height="8" rx="4" fill="{RD}"/>
<circle cx="160" cy="378" r="44" fill="#2E3742"/><circle cx="160" cy="378" r="20" fill="{ST}"/><circle cx="160" cy="378" r="8" fill="{STD}"/>
<circle cx="362" cy="378" r="44" fill="#2E3742"/><circle cx="362" cy="378" r="20" fill="{ST}"/><circle cx="362" cy="378" r="8" fill="{STD}"/>
<g fill="#FFFFFF"><circle cx="214" cy="198" r="26"/><circle cx="256" cy="180" r="34"/><circle cx="302" cy="196" r="28"/><circle cx="338" cy="210" r="18"/><circle cx="182" cy="214" r="16"/></g>
<g fill="#DCEBF7"><circle cx="262" cy="192" r="14"/><circle cx="220" cy="206" r="10"/><circle cx="306" cy="204" r="10"/></g>
<g fill="#FFFFFF"><circle cx="110" cy="318" r="18"/><circle cx="92" cy="346" r="12"/><circle cx="128" cy="344" r="10"/></g>'''
out['lavage-auto'] = card("#EEF6FE", "#DDECFB", car)
for k, v in out.items(): open(f'{k}.svg', 'w').write(v)
