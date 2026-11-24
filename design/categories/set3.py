from gen_b import *
o = {}
o['restaurants'] = card("#FFF4EC", "#FDE5D2", f'''
<ellipse cx="256" cy="372" rx="190" ry="34" fill="#FFFFFF"/><ellipse cx="256" cy="380" rx="190" ry="28" fill="#E9E4DF"/><ellipse cx="256" cy="366" rx="160" ry="20" fill="#FFFFFF"/>
<path d="M100 356 Q100 180 256 176 Q412 180 412 356 Z" fill="{ST}"/><path d="M300 182 Q412 206 412 356 L360 356 Q360 230 300 182 Z" fill="{STD}"/>
<path d="M140 320 Q150 230 220 206" fill="none" stroke="{STL}" stroke-width="16" stroke-linecap="round"/>
<rect x="88" y="344" width="336" height="22" rx="11" fill="{R}"/>
<rect x="236" y="140" width="40" height="40" rx="12" fill="{R}"/><rect x="226" y="168" width="60" height="16" rx="8" fill="{RD}"/>
<path d="M206 136 Q196 112 212 96 M256 126 Q246 102 262 86 M306 136 Q296 112 312 96" fill="none" stroke="#D8C2AE" stroke-width="10" stroke-linecap="round"/>''')
o['patisseries'] = card("#FFF0F5", "#FCDDE8", f'''
<path d="M96 300 L256 200 L416 300 L416 396 Q416 412 400 412 L112 412 Q96 412 96 396 Z" fill="#F7E1C8"/>
<path d="M96 300 L256 200 L416 300 Z" fill="#FFFFFF"/>
<rect x="96" y="300" width="320" height="34" fill="#F7A8C4"/><rect x="96" y="356" width="320" height="22" fill="{R}"/>
<path d="M96 300 Q120 330 144 300 Q168 330 192 300 Q216 330 240 300 Q264 330 288 300 Q312 330 336 300 Q360 330 384 300 Q400 320 416 300" fill="#FFFFFF"/>
<path d="M256 228 Q226 190 238 168 Q256 150 274 168 Q286 190 256 228 Z" fill="{R}"/><path d="M246 160 Q256 140 268 160" fill="none" stroke="#2EAD57" stroke-width="8" stroke-linecap="round"/>
<g fill="#FFE07A"><circle cx="244" cy="190" r="3"/><circle cx="262" cy="184" r="3"/><circle cx="256" cy="204" r="3"/></g>''')
o['boulangeries'] = card("#FFF8E6", "#FFEFC2", f'''
<g transform="rotate(-30 256 240)"><rect x="80" y="196" width="360" height="86" rx="43" fill="#D99A4E"/><rect x="80" y="240" width="360" height="42" rx="21" fill="#B87A32"/>
<g fill="#F2C98A"><path d="M130 214 Q150 206 168 226" stroke="#F2C98A" stroke-width="12" stroke-linecap="round" fill="none"/><path d="M200 210 Q220 202 238 222" stroke="#F2C98A" stroke-width="12" stroke-linecap="round" fill="none"/><path d="M270 210 Q290 202 308 222" stroke="#F2C98A" stroke-width="12" stroke-linecap="round" fill="none"/><path d="M340 210 Q360 202 378 222" stroke="#F2C98A" stroke-width="12" stroke-linecap="round" fill="none"/></g></g>
<path d="M150 410 Q150 320 256 320 Q362 320 362 410 Z" fill="#E0A55E"/><path d="M290 324 Q362 334 362 410 L320 410 Q322 350 290 324 Z" fill="#C4873E"/>
<path d="M210 350 L226 380 M256 340 L256 376 M302 350 L286 380" stroke="#F7D7A8" stroke-width="10" stroke-linecap="round"/>''')
o['fruits-legumes'] = card("#EEFAF0", "#D8F2DD", f'''
<g transform="rotate(35 340 300)"><path d="M330 170 Q370 170 368 210 L344 420 Q340 436 330 436 Q320 436 316 420 L292 210 Q290 170 330 170 Z" fill="#FF8A1F"/>
<path d="M346 176 Q368 186 368 210 L344 420 Q340 436 330 436 Z" fill="#E86E00"/><path d="M310 240 L336 236 M312 290 L338 286 M316 340 L338 336" stroke="#E86E00" stroke-width="6" stroke-linecap="round"/>
<path d="M330 172 Q300 120 312 100 Q330 130 330 172 Q340 120 362 106 Q362 140 330 172 Z" fill="#2EAD57"/></g>
<path d="M200 186 Q140 160 112 210 Q86 270 120 340 Q150 400 196 396 Q210 394 220 386 Q232 394 246 396 Q290 398 314 330 Q340 260 306 210 Q276 166 220 186 Z" fill="{R}"/>
<path d="M260 190 Q300 180 314 230 Q330 300 300 352 Q280 390 246 396 Q290 360 292 290 Q294 220 260 190 Z" fill="{RD}"/>
<path d="M220 186 Q222 150 240 130" fill="none" stroke="#6B3E26" stroke-width="10" stroke-linecap="round"/><path d="M228 160 Q260 120 290 140 Q262 176 228 160 Z" fill="#45C96F"/>
<ellipse cx="150" cy="250" rx="16" ry="34" fill="#FFFFFF" opacity=".45" transform="rotate(20 150 250)"/>''')
o['epiceries'] = card("#EEF6FE", "#DDECFB", f'''
<rect x="150" y="120" width="60" height="120" rx="10" fill="#F5B700"/><rect x="150" y="150" width="60" height="40" fill="#FFFFFF"/>
<rect x="214" y="100" width="70" height="140" rx="14" fill="#3B6FB6"/><rect x="224" y="140" width="50" height="50" rx="6" fill="#FFFFFF"/>
<rect x="290" y="140" width="68" height="100" rx="34" fill="#45C96F"/>
<path d="M96 230 L416 230 L390 400 Q386 420 366 420 L146 420 Q126 420 122 400 Z" fill="{R}"/><path d="M320 230 L416 230 L390 400 Q386 420 366 420 L342 420 Q362 412 366 392 Z" fill="{RD}"/>
<g stroke="{RD}" stroke-width="10"><path d="M150 270 L362 270 M156 320 L356 320 M162 370 L350 370"/><path d="M190 240 L200 410 M256 240 L256 410 M322 240 L312 410"/></g>
<path d="M140 232 Q140 150 196 150" fill="none" stroke="{STD}" stroke-width="14" stroke-linecap="round"/><path d="M372 232 Q372 150 316 150" fill="none" stroke="{STD}" stroke-width="14" stroke-linecap="round"/>''')
o['supermarches'] = card("#EEF2FE", "#DDE4FB", f'''
<path d="M70 120 L118 120 L156 330 L384 330" fill="none" stroke="#2E3742" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M126 160 L432 160 L404 290 Q400 306 384 306 L150 306 Z" fill="{R}"/><path d="M360 160 L432 160 L404 290 Q400 306 384 306 L366 306 Q382 300 386 284 Z" fill="{RD}"/>
<g stroke="{RD}" stroke-width="8"><path d="M140 206 L420 206 M150 256 L410 256"/><path d="M200 166 L208 300 M260 166 L264 300 M320 166 L320 300"/></g>
<circle cx="182" cy="378" r="30" fill="#2E3742"/><circle cx="182" cy="378" r="12" fill="{ST}"/><circle cx="360" cy="378" r="30" fill="#2E3742"/><circle cx="360" cy="378" r="12" fill="{ST}"/>''')
o['boucheries'] = card("#FEF0F0", "#FCDCDC", f'''
<path d="M150 170 Q230 110 330 140 Q420 170 410 260 Q400 350 300 380 Q190 410 130 340 Q80 270 150 170 Z" fill="#E2453C"/>
<path d="M330 140 Q420 170 410 260 Q400 350 300 380 Q370 330 372 260 Q374 190 330 140 Z" fill="#C2312A"/>
<path d="M150 170 Q230 110 330 140" fill="none" stroke="#FFFFFF" stroke-width="22" stroke-linecap="round"/>
<path d="M180 230 Q230 200 280 236 Q320 270 300 310" fill="none" stroke="#FFD0C8" stroke-width="14" stroke-linecap="round"/>
<circle cx="250" cy="270" r="30" fill="#FFF3EC"/><circle cx="250" cy="270" r="14" fill="#F2D6C4"/>''')
o['poissonneries'] = card("#EEF8FD", "#D6EEF9", f'''
<path d="M90 256 Q170 150 300 170 Q360 180 392 256 Q360 332 300 342 Q170 362 90 256 Z" fill="#3B9BF0"/>
<path d="M90 256 Q170 362 300 342 Q360 332 392 256 Z" fill="#2B7DD0"/><path d="M130 256 Q190 300 300 300" fill="none" stroke="#BFE0FF" stroke-width="8" stroke-linecap="round"/>
<path d="M380 256 L452 186 L440 256 L452 326 Z" fill="#2B7DD0"/>
<path d="M210 174 Q250 120 300 170 Z" fill="#2B7DD0"/>
<circle cx="150" cy="236" r="18" fill="#FFFFFF"/><circle cx="146" cy="236" r="9" fill="#1C232B"/>
<path d="M210 220 Q226 256 210 292" fill="none" stroke="#2B7DD0" stroke-width="8" stroke-linecap="round"/>
<g fill="#BFE0FF"><circle cx="110" cy="150" r="12"/><circle cx="84" cy="116" r="8"/><circle cx="120" cy="96" r="6"/></g>''')
o['pharmacies'] = card("#EEFAF0", "#D8F2DD", f'''
<rect x="136" y="110" width="240" height="240" rx="56" fill="#2EAD57"/><rect x="136" y="250" width="240" height="100" rx="40" fill="#23944A"/>
<path d="M226 150 L286 150 L286 200 L336 200 L336 260 L286 260 L286 310 L226 310 L226 260 L176 260 L176 200 L226 200 Z" fill="#FFFFFF"/>
<g transform="rotate(-35 380 370)"><rect x="320" y="344" width="130" height="56" rx="28" fill="#FFFFFF"/><rect x="385" y="344" width="65" height="56" rx="28" fill="{R}"/><rect x="385" y="344" width="30" height="56" fill="{R}"/></g>''')
o['coiffure'] = card("#F6F0FE", "#EBDFFC", f'''
<g transform="rotate(-20 256 256)"><rect x="300" y="90" width="44" height="330" rx="14" fill="#2E3742"/>
<g fill="#2E3742"><rect x="262" y="110" width="40" height="10" rx="5"/><rect x="262" y="140" width="40" height="10" rx="5"/><rect x="262" y="170" width="40" height="10" rx="5"/><rect x="262" y="200" width="40" height="10" rx="5"/><rect x="262" y="230" width="40" height="10" rx="5"/><rect x="262" y="260" width="40" height="10" rx="5"/><rect x="262" y="290" width="40" height="10" rx="5"/></g></g>
<g transform="rotate(20 220 260)"><path d="M210 90 L232 90 L232 290 L210 290 Z" fill="{ST}"/><path d="M232 90 L254 100 L242 290 L232 290 Z" fill="{STL}"/>
<circle cx="190" cy="350" r="44" fill="none" stroke="{R}" stroke-width="22"/><circle cx="276" cy="350" r="44" fill="none" stroke="{R}" stroke-width="22"/><circle cx="232" cy="296" r="10" fill="{STD}"/></g>''')
o['vetements'] = card("#FFF0F5", "#FCDDE8", f'''
<path d="M256 76 Q256 56 276 58 Q292 62 286 80 Q280 92 256 104 L130 156" fill="none" stroke="{STD}" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M256 104 L382 156" stroke="{STD}" stroke-width="10" stroke-linecap="round"/>
<path d="M198 140 L314 140 L420 196 L388 270 L346 252 L346 420 L166 420 L166 252 L124 270 L92 196 Z" fill="{R}"/>
<path d="M314 140 L420 196 L388 270 L346 252 L346 420 L310 420 L310 200 Z" fill="{RD}"/>
<path d="M214 140 Q256 186 298 140" fill="#FFFFFF"/>{house(256, 286, 2.4)}''')
o['telephonie'] = card("#EEF2FE", "#DDE4FB", f'''
<rect x="156" y="70" width="200" height="380" rx="36" fill="#2E3742"/><rect x="170" y="98" width="172" height="320" rx="16" fill="#FFFFFF"/>
<rect x="226" y="80" width="60" height="10" rx="5" fill="#1C232B"/>
<rect x="170" y="98" width="172" height="110" rx="16" fill="{R}"/><rect x="170" y="180" width="172" height="28" fill="{R}"/>{house(256, 146, 2.4)}
<g fill="#E3E7EC"><rect x="188" y="228" width="60" height="60" rx="14"/><rect x="264" y="228" width="60" height="60" rx="14"/><rect x="188" y="302" width="60" height="60" rx="14"/><rect x="264" y="302" width="60" height="60" rx="14"/></g>
<circle cx="218" cy="258" r="12" fill="#3B9BF0"/><circle cx="294" cy="258" r="12" fill="#2EAD57"/><circle cx="218" cy="332" r="12" fill="#F5B700"/><circle cx="294" cy="332" r="12" fill="{R}"/>''')
o['quincaillerie'] = card("#F3F5F8", "#E3E8EE", f'''
<g transform="rotate(-30 200 260)"><path d="M140 110 L260 110 L260 150 L140 150 Z" fill="{STD}"/><rect x="176" y="150" width="48" height="230" fill="{ST}"/>
<g stroke="{STD}" stroke-width="10"><path d="M176 180 L224 196 M176 214 L224 230 M176 248 L224 264 M176 282 L224 298 M176 316 L224 332 M176 350 L224 366"/></g></g>
<path d="M344 236 L392 264 L392 320 L344 348 L296 320 L296 264 Z" fill="{R}"/><path d="M344 236 L392 264 L392 320 L344 348 Z" fill="{RD}"/><circle cx="344" cy="292" r="22" fill="#F3F5F8"/>''')
o['librairies'] = card("#FFF8E6", "#FFEFC2", f'''
<path d="M256 150 Q196 116 86 128 L86 376 Q196 364 256 398 Z" fill="#FFFFFF"/><path d="M256 150 Q316 116 426 128 L426 376 Q316 364 256 398 Z" fill="#F4F1EC"/>
<path d="M86 376 Q196 364 256 398 Q316 364 426 376 L426 396 Q316 384 256 416 Q196 384 86 396 Z" fill="{R}"/>
<g stroke="#D8D2C8" stroke-width="8" stroke-linecap="round"><path d="M116 176 L226 186 M116 216 L226 226 M116 256 L226 266 M116 296 L200 304"/><path d="M286 186 L396 176 M286 226 L396 216 M286 266 L396 256 M286 306 L370 298"/></g>
<path d="M330 110 L330 190 L350 172 L370 190 L370 110 Z" fill="{R}"/>''')
o['fleuristes'] = card("#FFF0F5", "#FCDDE8", f'''
<g stroke="#2EAD57" stroke-width="10" stroke-linecap="round"><path d="M256 330 L200 190 M256 330 L256 170 M256 330 L314 190"/></g>
<path d="M200 230 Q170 200 190 180 Q210 204 200 230 Z" fill="#45C96F"/><path d="M314 240 Q350 220 340 190 Q310 206 314 240 Z" fill="#45C96F"/>
<g><circle cx="200" cy="172" r="40" fill="{R}"/><circle cx="200" cy="172" r="18" fill="#FFE27A"/></g>
<g><circle cx="256" cy="140" r="44" fill="#F7A8C4"/><circle cx="256" cy="140" r="20" fill="#FFE27A"/></g>
<g><circle cx="318" cy="180" r="38" fill="#A97CF0"/><circle cx="318" cy="180" r="16" fill="#FFE27A"/></g>
<path d="M186 290 L326 290 L290 430 L222 430 Z" fill="{R}"/><path d="M270 290 L326 290 L290 430 L272 430 Z" fill="{RD}"/>
<path d="M226 320 Q256 350 286 320" fill="none" stroke="#FFFFFF" stroke-width="10" stroke-linecap="round"/>''')
o['autres-commerces'] = card("#FEF0F0", "#FCDCDC", f'''
<rect x="110" y="200" width="292" height="210" rx="10" fill="#FFFFFF"/><rect x="350" y="200" width="52" height="210" fill="#E3E7EC"/>
<path d="M96 140 L416 140 L432 210 L80 210 Z" fill="{R}"/>
<g fill="#FFFFFF"><path d="M140 140 L176 140 L170 210 L128 210 Z"/><path d="M220 140 L256 140 L256 210 L214 210 Z" transform="translate(6 0)"/><path d="M300 140 L336 140 L344 210 L302 210 Z"/></g>
<path d="M80 210 Q102 240 124 210 Q146 240 168 210 Q190 240 212 210 Q234 240 256 210 Q278 240 300 210 Q322 240 344 210 Q366 240 388 210 Q410 240 432 210 Z" fill="{RD}"/>
<rect x="140" y="270" width="100" height="80" rx="8" fill="#CFE8FA"/><rect x="276" y="270" width="80" height="140" rx="8" fill="{R}"/><circle cx="342" cy="344" r="6" fill="#FFFFFF"/>
<rect x="196" y="96" width="120" height="44" rx="10" fill="#2E3742"/>{house(256, 110, 1.4)}''')
for k, v in o.items(): open(f'{k}.svg', 'w').write(v)
print(len(o))
