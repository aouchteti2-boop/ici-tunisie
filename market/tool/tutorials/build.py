"""Storyboard : « كيفاش تعمل حانوتك على LENA » — 11 étapes, une vidéo par étape + la vidéo complète."""
import sys
from compose import *

T = 11
STEPS = []


def step(fn):
    STEPS.append(fn); return fn


@step
def s01(P):
    return [scene_phone(P, 's01', 1, T, 'اعمل حساب في LENA', [
        ('06-connexion.jpg', 'حلّ LENA وانزل على <b>Créer un compte</b>.', 'Ouvrez LENA et touchez « Créer un compte ».', (275, 299)),
        ('06-connexion.jpg', 'اكتب النومرو متاعك وكلمة السرّ، ومبعد <b>Se connecter</b>. LENA تبعثلك كود باش تثبّت النومرو.', 'Saisissez votre numéro et un mot de passe, puis confirmez le numéro avec le code reçu.', (195, 707)),
    ])]


@step
def s02(P):
    return [scene_phone(P, 's02', 2, T, 'ولّي تاجر', [
        ('32-client-profil.jpg', 'من <b>Profil</b>، انزل على <b>Vendre sur LENA</b>.', 'Dans Profil, touchez « Vendre sur LENA ».', (300, 263)),
        ('4j-inscription-commercant.jpg', 'اختار <b>Commerçant</b> إذا عندك حانوت، ولا <b>Particulier</b> إذا تبيع حوايج مستعملة.', 'Choisissez « Commerçant » (boutique) ou « Particulier » (objets d’occasion).', (200, 170)),
        ('3i-client-devenir-vendeur.jpg', 'اكتب اسم الحانوت، وإذا عندك زيد الـRNE وتصويرة الباتيندة، ومبعد <b>Envoyer à LENA</b>.', 'Indiquez le nom de la boutique (RNE et patente si vous les avez), puis « Envoyer à LENA ».', (195, 456)),
    ])]


@step
def s03(P):
    return [scene_phone(P, 's03', 3, T, 'اقبل شروط LENA', [
        ('40-commercant.jpg', 'في الصفحة الأولى انزل على <b>Lire les conditions</b>.', 'Sur l’accueil, touchez « Lire les conditions ».', (195, 297)),
        ('47-commercant-conditions.jpg', 'اقرا الشروط: 0% عمولة، LENA تاخذ من مصاريف التوصيل. علّم المربّع واقبل.', 'Lisez les conditions (0 % de commission), cochez la case et acceptez.', (355, 838)),
    ])]


@step
def s04(P):
    return [scene_phone(P, 's04', 4, T, 'زيد المنتوجات متاعك', [
        ('40-commercant-s1.jpg', 'في <b>Vendre</b>، انزل على <b>Ajouter un produit</b>.', 'Dans « Vendre », touchez « Ajouter un produit ».', (100, 590)),
        ('45-commercant-nouveau-produit.jpg', 'زيد تصويرتين على الأقل من المنتوج الحقيقي.', 'Ajoutez au moins 2 vraies photos du produit.', (60, 200)),
        ('45-commercant-nouveau-produit.jpg', 'اكتب الاسم، الصنف، السوم والستوك.', 'Saisissez le nom, la catégorie, le prix et le stock.', (195, 288)),
        ('45-commercant-nouveau-produit.jpg', 'اكتب وصف واضح، ولا خلّي <b>LENA IA</b> تكتبهولك بلاش.', 'Écrivez une description claire, ou laissez LENA IA l’écrire gratuitement.', (195, 575)),
        ('40-commercant-s1.jpg', 'عندك بوستات في فيسبوك ولا إنستغرام؟ انزل على <b>Importer mes posts</b>.', 'Vos produits sont sur Facebook ou Instagram ? Touchez « Importer mes posts ».', (290, 690)),
        ('46-commercant-import-posts.jpg', 'حطّ الروابط، وLENA تعمل كل منتوج بالتصويرة والاسم والسوم. ثبّت ومبعد فعّل.', 'Collez les liens : LENA crée chaque produit avec photo, nom et prix. Vérifiez puis activez.', (195, 383)),
    ])]


@step
def s05(P):
    return [
        scene_phone(P, 's05a', 5, T, 'اعمل السيت متاعك', [
            ('40-commercant.jpg', 'الفوق في <b>Mon site LENA</b>، انزل على <b>Modifier</b> (ولا <b>Créer mon site</b>).', 'En haut, dans « Mon site LENA », touchez « Modifier » (ou « Créer mon site »).', (318, 173)),
        ], dur_each=4.4),
        scene_rec(P, 's05b', 5, T, 'اعمل السيت متاعك', 'studio_slug', [
            (0, 'اختار اسم الرابط متاع السيت: حروف لاتينية وأرقام.', 'Choisissez le nom du lien de votre site : lettres sans accents et chiffres.'),
            (6.5, 'انزل على <b>Créer mon site</b>. المحرّر LENA Studio يتحلّ.', 'Touchez « Créer mon site » : l’éditeur LENA Studio s’ouvre.'),
        ]),
    ]


@step
def s06(P):
    return [scene_rec(P, 's06', 6, T, 'اختار الشكل', 'studio_style', [
        (0, 'في باب <b>Style</b>، اختار قالب من 14. السيت يتبدّل قدّامك طول.', 'Onglet « Style » : choisissez l’un des 14 modèles, l’aperçu change tout de suite.'),
        (9.5, 'بدّل اللون باللون متاع الحانوت متاعك.', 'Changez la couleur pour celle de votre boutique.'),
        (13.5, 'اختار الخطّ اللي يعجبك.', 'Choisissez la police.'),
    ])]


@step
def s07(P):
    return [scene_rec(P, 's07', 7, T, 'زيد أقسام بالسحب', 'studio_add', [
        (0, 'في باب <b>Ajouter</b>، اسحب قسم وحطّو في السيت في البلاصة اللي تحب.', 'Onglet « Ajouter » : glissez une section et déposez-la où vous voulez dans le site.'),
        (5.5, 'اكتب النصوص: كل حرف يبان طول في المعاينة.', 'Écrivez les textes : chaque lettre apparaît tout de suite dans l’aperçu.'),
        (19, 'ولا انزل على قسم باش يتزاد، كيف الأسئلة المتكرّرة.', 'Ou touchez une section pour l’ajouter, comme les questions fréquentes.'),
    ], speed=1.15)]


@step
def s08(P):
    return [scene_rec(P, 's08', 8, T, 'رتّب الصفحة', 'studio_page', [
        (0, 'في باب <b>Page</b>، اسحب الأقسام باش تبدّل الترتيب.', 'Onglet « Page » : glissez les sections pour changer l’ordre.'),
        (4.5, 'العين تخبّي القسم ولا ترجّعو.', 'L’œil masque ou réaffiche une section.'),
        (8, 'انزل على أي قسم في السيت باش تبدّلو مباشرة.', 'Touchez une section dans l’aperçu pour la modifier directement.'),
    ])]


@step
def s09(P):
    return [
        scene_rec(P, 's09a', 9, T, 'شوف وانشر', 'studio_publish', [
            (0, 'شوف السيت على <b>تليفون</b>، <b>تابلات</b> و<b>كمبيوتر</b>.', 'Regardez le site sur mobile, tablette et ordinateur.'),
            (7, 'كل شي يتسجّل وحدو كمسودّة. كي تكون حاضر، انزل على <b>Publier</b>.', 'Tout est enregistré en brouillon. Quand c’est prêt, touchez « Publier ».'),
        ]),
        scene_rec(P, 's09b', 9, T, 'شوف وانشر', 'site_live', [
            (0, 'هذا السيت متاعك كيف ما يشوفو الحريف، والخلاص عند الاستلام.', 'Voici votre site tel que le client le voit, avec paiement à la livraison.'),
        ], phone=True),
        scene_phone(P, 's09c', 9, T, 'شوف وانشر', [
            ('40-commercant-s2.jpg', 'ابعث الرابط للحرفاء: <b>Partager ma boutique</b>.', 'Envoyez le lien aux clients : « Partager ma boutique ».', (107, 607)),
        ], dur_each=4.4),
    ]


@step
def s10(P):
    return [scene_rec(P, 's10', 10, T, 'بدّل من التليفون', 'studio_mobile', [
        (0, 'المحرّر يخدم حتى على التليفون: زيد قسم من <b>Ajouter</b>.', 'L’éditeur marche aussi sur téléphone : ajoutez une section.'),
        (3.4, 'انزل على <b>Aperçu</b> باش تشوف النتيجة، و<b>Modifier</b> باش ترجع.', '« Aperçu » pour voir le résultat, « Modifier » pour revenir.'),
    ], phone=True)]


@step
def s11(P):
    return [scene_phone(P, 's11', 11, T, 'استقبل الطلبيات', [
        ('40-commercant-s1.jpg', 'في <b>Aujourd’hui</b> تشوف الطلبيات اللي تستنّى القبول.', 'Dans « Aujourd’hui », voyez les commandes à accepter.', (57, 455)),
        ('42-commercant-commandes.jpg', 'في <b>Commandes</b>: اقبل، حضّر الكولي، وشركة التوصيل تهزّو.', 'Dans « Commandes » : acceptez, préparez le colis, la société de livraison le récupère.', (78, 93)),
        ('40-commercant-s3.jpg', 'الأدوات الكل مرتّبة: الحرفاء، البروموات، LENA IA، الفريق والأتمتة.', 'Tous les outils sont rangés : clients, promos, LENA IA, équipe, automatisations.', None),
        ('4i-commercant-ia.jpg', '<b>LENA IA</b> بلاش: تكتب الأوصاف ونصوص السيت، وإنت تقرّر.', 'LENA IA, gratuite : elle écrit descriptions et textes, vous décidez.', (283, 294)),
    ])]


INTRO = lambda P: scene_title(P, 'intro', 'كيفاش تعمل حانوتك على LENA', 'من الحساب حتى أول طلبية، خطوة بخطوة', 'Créer sa boutique sur LENA, étape par étape', 4.5)
OUTRO = lambda P: scene_title(P, 'outro', 'حانوتك حاضر!', 'LENA: بيع بالثقة، والخلاص عند الاستلام', 'Votre boutique est prête. Vendez en confiance avec LENA.', 4.0)
NAMES = ['01-compte', '02-devenir-commercant', '03-conditions', '04-produits', '05-creer-le-site', '06-style', '07-sections', '08-organiser',
         '09-publier-partager', '10-telephone', '11-commandes-et-outils']

if __name__ == '__main__':
    P = Painter()
    only = sys.argv[1:]
    intro, outro = INTRO(P), OUTRO(P)
    full = [intro]
    for i, fn in enumerate(STEPS):
        if only and str(i + 1) not in only and 'all' not in only:
            continue
        parts = fn(P)
        dest = OUT / f'LENA-tuto-{NAMES[i]}.mp4'
        concat(parts, dest)
        print('ok', dest.name)
        full += parts
    if not only or 'all' in only:
        concat(full + [outro], OUT / 'LENA-tuto-complet.mp4')
        print('ok complet')
    P.close()
