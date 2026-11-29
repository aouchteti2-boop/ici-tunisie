# Nouvelles catégories (bouton « Plus ») — même style que les autres illustrations Houmti
R="#B4F505"; RD="#6FA300"; RL="#D6FF66"; ST="#B8C0CA"; STL="#E3E7EC"; STD="#8E98A4"; DK="#2E3742"; W="#3B9BF0"; WL="#BFE0FF"
def card(bg, deco, inner):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
<rect width="512" height="512" rx="112" fill="{bg}"/>
<circle cx="256" cy="246" r="178" fill="{deco}"/>
<ellipse cx="256" cy="440" rx="160" ry="18" fill="#0B1B2B" opacity=".09"/>
{inner}
</svg>'''
o={}
# Opticiens : lunettes
o['opticiens']=card("#EEF6FE","#DDECFB",f'''
<path d="M96 236 Q100 196 140 196 L210 196 Q236 196 236 222 L236 252 Q236 316 168 316 Q104 316 98 262 Z" fill="{DK}"/>
<path d="M416 236 Q412 196 372 196 L302 196 Q276 196 276 222 L276 252 Q276 316 344 316 Q408 316 414 262 Z" fill="{DK}"/>
<path d="M114 240 Q118 212 146 212 L206 212 Q220 212 220 228 L220 254 Q220 300 168 300 Q118 300 114 260 Z" fill="{WL}"/>
<path d="M398 240 Q394 212 366 212 L306 212 Q292 212 292 228 L292 254 Q292 300 344 300 Q394 300 398 260 Z" fill="{WL}"/>
<path d="M136 226 L176 226 L140 270 Z" fill="#FFFFFF" opacity=".7"/><path d="M314 226 L354 226 L318 270 Z" fill="#FFFFFF" opacity=".7"/>
<path d="M230 220 Q256 200 282 220" fill="none" stroke="{DK}" stroke-width="16" stroke-linecap="round"/>
<path d="M98 220 L60 186" stroke="{R}" stroke-width="18" stroke-linecap="round"/><path d="M414 220 L452 186" stroke="{R}" stroke-width="18" stroke-linecap="round"/>
<rect x="190" y="350" width="132" height="24" rx="12" fill="{R}"/><rect x="190" y="362" width="132" height="12" rx="6" fill="{RD}"/>''')
# Pressing : cintre + chemise
o['pressing']=card("#F6F0FE","#EBDFFC",f'''
<path d="M256 96 Q256 70 276 70 Q296 70 296 90 Q296 106 256 120" fill="none" stroke="{STD}" stroke-width="12" stroke-linecap="round"/>
<path d="M256 120 L120 196 L392 196 Z" fill="none" stroke="{STD}" stroke-width="12" stroke-linejoin="round"/>
<path d="M150 190 L210 170 L256 196 L302 170 L362 190 L400 260 L356 280 L346 252 L346 404 L166 404 L166 252 L156 280 L112 260 Z" fill="{R}"/>
<path d="M346 252 L346 404 L310 404 L310 230 Z" fill="{RD}"/>
<path d="M210 170 L256 220 L302 170 L282 166 L256 196 L230 166 Z" fill="#FFFFFF"/>
<circle cx="256" cy="262" r="7" fill="{RD}"/><circle cx="256" cy="302" r="7" fill="{RD}"/><circle cx="256" cy="342" r="7" fill="{RD}"/>
<rect x="196" y="270" width="36" height="8" rx="4" fill="{RL}"/>''')
# Électronique : télévision
o['electronique']=card("#EEF2FE","#DDE4FB",f'''
<rect x="92" y="130" width="328" height="210" rx="22" fill="{DK}"/>
<rect x="110" y="148" width="292" height="174" rx="12" fill="{W}"/>
<path d="M110 260 Q190 200 260 250 Q330 300 402 220 L402 310 Q402 322 390 322 L122 322 Q110 322 110 310 Z" fill="{WL}" opacity=".8"/>
<path d="M128 166 L200 166 L136 230 Z" fill="#FFFFFF" opacity=".35"/>
<rect x="236" y="340" width="40" height="40" fill="{STD}"/>
<rect x="176" y="376" width="160" height="22" rx="11" fill="{R}"/><rect x="176" y="388" width="160" height="10" rx="5" fill="{RD}"/>
<circle cx="392" cy="330" r="6" fill="{R}"/>''')
# Parfumerie : flacon
o['parfumerie']=card("#FFF0F5","#FCDDE8",f'''
<rect x="226" y="96" width="60" height="44" rx="10" fill="{DK}"/>
<rect x="238" y="136" width="36" height="28" fill="{STD}"/>
<rect x="150" y="160" width="212" height="236" rx="46" fill="{R}"/>
<path d="M300 160 L316 160 Q362 160 362 206 L362 350 Q362 396 316 396 L300 396 Q336 390 336 346 L336 210 Q336 166 300 160 Z" fill="{RD}"/>
<rect x="176" y="190" width="18" height="150" rx="9" fill="{RL}" opacity=".9"/>
<rect x="196" y="250" width="120" height="70" rx="12" fill="#FFFFFF"/>
<path d="M256 268 L268 290 L256 304 L244 290 Z" fill="{RD}"/>
<g fill="#E879A6"><circle cx="390" cy="130" r="9"/><circle cx="414" cy="104" r="6"/><circle cx="420" cy="146" r="5"/></g>''')
# Animalerie : patte
o['animaleries']=card("#FFF6EA","#FCE8CC",f'''
<ellipse cx="256" cy="310" rx="96" ry="80" fill="{R}"/>
<path d="M330 260 Q352 300 340 340 Q326 384 256 390 Q330 360 330 300 Z" fill="{RD}"/>
<ellipse cx="160" cy="206" rx="36" ry="46" fill="{R}" transform="rotate(-20 160 206)"/>
<ellipse cx="226" cy="150" rx="36" ry="48" fill="{R}"/>
<ellipse cx="300" cy="150" rx="36" ry="48" fill="{R}"/>
<ellipse cx="362" cy="206" rx="36" ry="46" fill="{R}" transform="rotate(20 362 206)"/>
<ellipse cx="216" cy="286" rx="18" ry="26" fill="{RL}" opacity=".8"/>
<ellipse cx="216" cy="136" rx="10" ry="16" fill="{RL}" opacity=".8"/>''')
# Bijouterie : diamant
o['bijouteries']=card("#EEF6FE","#DDECFB",f'''
<path d="M150 180 L200 120 L312 120 L362 180 L256 380 Z" fill="{W}"/>
<path d="M150 180 L362 180 L256 380 Z" fill="{WL}"/>
<path d="M200 120 L230 180 L256 120 L282 180 L312 120" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linejoin="round" opacity=".8"/>
<path d="M150 180 L256 380 L230 180 Z" fill="#FFFFFF" opacity=".45"/>
<path d="M282 180 L256 380 L362 180 Z" fill="#7DB8F2"/>
<g fill="{R}"><path d="M388 110 L396 130 L416 138 L396 146 L388 166 L380 146 L360 138 L380 130 Z"/><path d="M118 292 L124 306 L138 312 L124 318 L118 332 L112 318 L98 312 L112 306 Z"/></g>''')
# Meubles et déco : fauteuil
o['meubles-deco']=card("#FFF6EA","#FCE8CC",f'''
<rect x="150" y="120" width="212" height="160" rx="40" fill="{R}"/>
<rect x="320" y="120" width="42" height="160" rx="20" fill="{RD}"/>
<rect x="100" y="210" width="70" height="150" rx="30" fill="{RD}"/>
<rect x="342" y="210" width="70" height="150" rx="30" fill="{RD}"/>
<rect x="150" y="256" width="212" height="92" rx="24" fill="{R}"/>
<rect x="166" y="140" width="70" height="12" rx="6" fill="{RL}"/>
<rect x="128" y="352" width="24" height="52" rx="8" fill="#7A4A2E"/><rect x="360" y="352" width="24" height="52" rx="8" fill="#7A4A2E"/>''')
# Pièces auto : roue + clé
o['pieces-auto']=card("#F1F4F7","#E2E7EC",f'''
<circle cx="236" cy="246" r="130" fill="{DK}"/>
<circle cx="236" cy="246" r="84" fill="{ST}"/><circle cx="236" cy="246" r="68" fill="{STL}"/>
<g fill="{STD}"><rect x="228" y="182" width="16" height="128" rx="8"/><rect x="172" y="238" width="128" height="16" rx="8"/></g>
<circle cx="236" cy="246" r="26" fill="{R}"/><circle cx="236" cy="246" r="10" fill="{RD}"/>
<g transform="rotate(40 360 360)"><rect x="300" y="344" width="150" height="34" rx="17" fill="{R}"/><rect x="300" y="362" width="150" height="16" rx="8" fill="{RD}"/>
<path d="M440 330 Q480 330 480 361 Q480 392 440 392 L440 374 L460 374 L460 348 L440 348 Z" fill="{STD}"/></g>''')
# Salles de sport : haltère
o['salles-sport']=card("#EEFAF0","#D8F2DD",f'''
<rect x="150" y="234" width="212" height="36" rx="12" fill="{STD}"/>
<rect x="104" y="166" width="50" height="172" rx="16" fill="{R}"/><rect x="104" y="250" width="50" height="88" rx="16" fill="{RD}"/>
<rect x="358" y="166" width="50" height="172" rx="16" fill="{R}"/><rect x="358" y="250" width="50" height="88" rx="16" fill="{RD}"/>
<rect x="66" y="196" width="40" height="112" rx="14" fill="{DK}"/><rect x="406" y="196" width="40" height="112" rx="14" fill="{DK}"/>
<rect x="114" y="178" width="12" height="70" rx="6" fill="{RL}"/><rect x="368" y="178" width="12" height="70" rx="6" fill="{RL}"/>''')
# Jouets : cubes
o['jouets']=card("#FFF8E6","#F1FCD2",f'''
<rect x="110" y="238" width="140" height="140" rx="20" fill="{W}"/><rect x="210" y="238" width="40" height="140" rx="16" fill="#2F7FD0"/>
<text x="168" y="340" font-family="Arial, sans-serif" font-weight="900" font-size="90" fill="#FFFFFF" text-anchor="middle">A</text>
<rect x="262" y="238" width="140" height="140" rx="20" fill="{R}"/><rect x="362" y="238" width="40" height="140" rx="16" fill="{RD}"/>
<text x="320" y="340" font-family="Arial, sans-serif" font-weight="900" font-size="90" fill="{DK}" text-anchor="middle">B</text>
<rect x="186" y="96" width="140" height="140" rx="20" fill="#F59E0B"/><rect x="286" y="96" width="40" height="140" rx="16" fill="#C97F06"/>
<text x="244" y="198" font-family="Arial, sans-serif" font-weight="900" font-size="90" fill="#FFFFFF" text-anchor="middle">C</text>''')
# Couture : bobine + aiguille
o['couture-retouches']=card("#FFF0F5","#FCDDE8",f'''
<rect x="150" y="120" width="170" height="30" rx="12" fill="#7A4A2E"/><rect x="150" y="340" width="170" height="30" rx="12" fill="#7A4A2E"/>
<rect x="170" y="146" width="130" height="198" fill="{R}"/>
<g stroke="{RD}" stroke-width="8"><line x1="170" y1="180" x2="300" y2="196"/><line x1="170" y1="220" x2="300" y2="236"/><line x1="170" y1="260" x2="300" y2="276"/><line x1="170" y1="300" x2="300" y2="316"/></g>
<path d="M300 300 Q380 300 380 240 Q380 170 420 150" fill="none" stroke="{RD}" stroke-width="7" stroke-linecap="round"/>
<g transform="rotate(30 420 160)"><rect x="414" y="80" width="12" height="190" rx="6" fill="{STD}"/><ellipse cx="420" cy="100" rx="3" ry="10" fill="#FFF0F5"/></g>''')
# Traiteur : cloche de service
o['traiteur']=card("#FBF2EA","#F3E3D3",f'''
<path d="M120 320 Q120 170 256 170 Q392 170 392 320 Z" fill="{STL}"/>
<path d="M310 182 Q392 210 392 320 L340 320 Q340 230 296 192 Z" fill="{ST}"/>
<path d="M150 290 Q156 220 210 196" fill="none" stroke="#FFFFFF" stroke-width="14" stroke-linecap="round"/>
<circle cx="256" cy="160" r="20" fill="{STD}"/>
<rect x="90" y="320" width="332" height="30" rx="15" fill="{R}"/><rect x="90" y="336" width="332" height="14" rx="7" fill="{RD}"/>
<g fill="#D8C2AE"><path d="M196 140 Q186 116 200 96" fill="none" stroke="#D8C2AE" stroke-width="10" stroke-linecap="round"/><path d="M316 140 Q306 116 320 96" fill="none" stroke="#D8C2AE" stroke-width="10" stroke-linecap="round"/></g>''')
# Garde d'enfants : poussette
o['garde-enfants']=card("#EEF6FE","#DDECFB",f'''
<path d="M140 150 Q140 290 280 290 L360 290 L360 230 Q360 150 280 150 Z" fill="{R}"/>
<path d="M280 150 Q360 150 360 230 L280 230 Z" fill="{RD}"/>
<path d="M150 200 Q160 270 230 280" fill="none" stroke="{RL}" stroke-width="12" stroke-linecap="round"/>
<path d="M360 230 L400 150 L430 150" fill="none" stroke="{DK}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M180 290 L170 330 M330 290 L340 330" stroke="{STD}" stroke-width="12" stroke-linecap="round"/>
<circle cx="170" cy="356" r="34" fill="{DK}"/><circle cx="170" cy="356" r="14" fill="{ST}"/>
<circle cx="340" cy="356" r="34" fill="{DK}"/><circle cx="340" cy="356" r="14" fill="{ST}"/>''')
# Aide aux personnes âgées : mains + cœur
o['aide-seniors']=card("#EEFAF0","#D8F2DD",f'''
<path d="M256 312 Q160 250 160 190 Q160 150 200 146 Q236 144 256 176 Q276 144 312 146 Q352 150 352 190 Q352 250 256 312 Z" fill="#E5484D"/>
<ellipse cx="206" cy="182" rx="16" ry="22" fill="#FFFFFF" opacity=".45"/>
<path d="M70 330 Q130 300 190 320 L270 340 Q290 348 280 366 Q272 378 252 372 L210 362" fill="none" stroke="{R}" stroke-width="34" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M442 330 Q382 300 322 320 L242 340" fill="none" stroke="{RD}" stroke-width="34" stroke-linecap="round" stroke-linejoin="round"/>''')
# Vitrerie et aluminium : fenêtre
o['vitrerie-aluminium']=card("#EEF6FE","#DDECFB",f'''
<rect x="120" y="100" width="272" height="300" rx="16" fill="{STD}"/>
<rect x="138" y="118" width="110" height="126" rx="6" fill="{WL}"/><rect x="264" y="118" width="110" height="126" rx="6" fill="{WL}"/>
<rect x="138" y="258" width="110" height="124" rx="6" fill="{WL}"/><rect x="264" y="258" width="110" height="124" rx="6" fill="{WL}"/>
<path d="M150 130 L200 130 L150 190 Z" fill="#FFFFFF" opacity=".8"/><path d="M276 270 L326 270 L276 330 Z" fill="#FFFFFF" opacity=".8"/>
<rect x="100" y="396" width="312" height="22" rx="11" fill="{R}"/><rect x="100" y="406" width="312" height="12" rx="6" fill="{RD}"/>''')
# Étanchéité : toit + goutte barrée
o['etancheite']=card("#F1F4F7","#E2E7EC",f'''
<path d="M86 250 L256 110 L426 250 L390 250 L256 144 L122 250 Z" fill="#D9534F"/>
<path d="M122 250 L256 144 L390 250 L390 400 L122 400 Z" fill="{STL}"/>
<rect x="210" y="300" width="92" height="100" rx="8" fill="{STD}"/>
<path d="M256 186 Q290 236 290 256 A34 34 0 0 1 222 256 Q222 236 256 186 Z" fill="{W}"/>
<path d="M208 210 L304 290" stroke="#E5484D" stroke-width="16" stroke-linecap="round"/>
<path d="M120 250 L392 250" stroke="{R}" stroke-width="18" stroke-linecap="round"/>''')
# Désinsectisation : pulvérisateur + insecte
o['desinsectisation']=card("#EEFAF0","#D8F2DD",f'''
<rect x="110" y="190" width="120" height="200" rx="26" fill="{R}"/><rect x="196" y="190" width="34" height="200" rx="16" fill="{RD}"/>
<rect x="140" y="150" width="60" height="44" rx="10" fill="{DK}"/><path d="M200 160 L250 150 L250 176 L200 178 Z" fill="{DK}"/>
<rect x="128" y="230" width="16" height="120" rx="8" fill="{RL}"/>
<g fill="{W}" opacity=".7"><circle cx="276" cy="160" r="8"/><circle cx="300" cy="148" r="6"/><circle cx="298" cy="176" r="6"/></g>
<ellipse cx="352" cy="266" rx="40" ry="54" fill="{DK}"/><circle cx="352" cy="200" r="22" fill="{DK}"/>
<g stroke="{DK}" stroke-width="8" stroke-linecap="round"><line x1="312" y1="250" x2="284" y2="236"/><line x1="312" y1="280" x2="282" y2="290"/><line x1="392" y1="250" x2="420" y2="236"/><line x1="392" y1="280" x2="422" y2="290"/></g>
<path d="M300 200 L404 330" stroke="#E5484D" stroke-width="16" stroke-linecap="round"/>''')
# Ferronnerie et soudure : enclume + marteau
o['ferronnerie']=card("#FFF4EC","#FDE5D2",f'''
<path d="M110 250 L400 250 Q400 290 360 300 L330 300 L330 340 L380 380 L150 380 L200 340 L200 300 L170 300 Q110 300 110 250 Z" fill="{DK}"/>
<path d="M110 250 L400 250 L400 262 L110 262 Z" fill="{STD}"/>
<g transform="rotate(-30 300 150)"><rect x="290" y="100" width="22" height="170" rx="10" fill="#7A4A2E"/><rect x="250" y="80" width="104" height="52" rx="10" fill="{R}"/><rect x="250" y="110" width="104" height="22" rx="8" fill="{RD}"/></g>
<g fill="#F59E0B"><circle cx="200" cy="220" r="7"/><circle cx="170" cy="196" r="5"/><circle cx="230" cy="190" r="5"/></g>''')
if __name__=='__main__':
    import subprocess
    for k,v in o.items():
        open(f'{k}.svg','w').write(v)
        subprocess.run(['rsvg-convert','-w','384','-h','384',f'{k}.svg','-o',f'../../assets/categories/{k}.png'],check=True)
    print(len(o))
