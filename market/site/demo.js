// Boutique d'exemple pour montrer les modèles (/b/exemple?demo&t=luxe). Aucune donnée réelle.
window.LENA_DEMO = {
  id: 'demo', name: 'Maison Yasmine', description: 'Montres, parfums et accessoires choisis avec soin. Livraison partout en Tunisie.',
  verified: true, phone: '99000000', rating: 4.8, ratings_count: 126, logo: null, cover: '/b/demo/cover.jpg',
  socials: { instagram: 'maison.yasmine', facebook: 'maisonyasmine', tiktok: 'maison.yasmine' }, site: { show_whatsapp: false },
  collections: [
    { id: 'c1', name: 'Idées cadeaux', description: 'Montres, parfums et sacs pour faire plaisir.', products: ['d1', 'd2', 'd3', 'd8'] },
    { id: 'c2', name: 'Maison', description: 'Pour une maison chaleureuse.', products: ['d6', 'd7', 'd9'] },
    { id: 'c3', name: 'Sport et son', products: ['d4', 'd5'] },
  ],
  products: [
    { id: 'd1', name: 'Montre classique cuir marron', price: 129, old_price: 159, images: ['/b/demo/montre.jpg'], category_id: 1, category: 'Montres', category_ar: 'ساعات', stock: 8, description: 'Boîtier doré 40 mm, bracelet en cuir véritable, étanche 3 ATM. Garantie 1 an.' },
    { id: 'd2', name: 'Parfum floral 100 ml', price: 89, images: ['/b/demo/parfum.jpg'], category_id: 2, category: 'Beauté', category_ar: 'تجميل', stock: 12, description: 'Notes de rose et de jasmin, tenue longue durée.' },
    { id: 'd3', name: 'Sac à main en cuir', price: 149, old_price: 189, images: ['/b/demo/sac.jpg'], category_id: 3, category: 'Sacs', category_ar: 'صاكوات', stock: 5, description: 'Cuir pleine fleur, fermeture magnétique, poche intérieure.' },
    { id: 'd4', name: 'Baskets blanches orange', price: 119, images: ['/b/demo/baskets.jpg'], category_id: 4, category: 'Chaussures', category_ar: 'صبابط', stock: 20, description: 'Semelle confortable, du 36 au 45.' },
    { id: 'd5', name: 'Casque sans fil', price: 99, old_price: 129, images: ['/b/demo/casque.jpg'], category_id: 5, category: 'Électronique', category_ar: 'إلكترونيك', stock: 9, description: 'Bluetooth 5.3, 30 h d’autonomie, réduction de bruit.' },
    { id: 'd6', name: 'Tasse en céramique', price: 25, images: ['/b/demo/tasse.jpg'], category_id: 6, category: 'Maison', category_ar: 'دار', stock: 30, description: 'Céramique artisanale, 350 ml.' },
    { id: 'd7', name: 'Plante d’intérieur et pot', price: 45, images: ['/b/demo/plante.jpg'], category_id: 6, category: 'Maison', category_ar: 'دار', stock: 7, description: 'Facile d’entretien, pot en terre cuite.' },
    { id: 'd8', name: 'Rouge à lèvres mat', price: 35, old_price: 45, images: ['/b/demo/rouge.jpg'], category_id: 2, category: 'Beauté', category_ar: 'تجميل', stock: 0, description: 'Tenue 12 h, teinte rouge cerise.' },
    { id: 'd9', name: 'Miel de thym 500 g', price: 32, images: ['/b/demo/miel.jpg'], category_id: 7, category: 'Épicerie', category_ar: 'عطرية', stock: 40, description: 'Miel naturel de la région de Zaghouan.' },
  ],
};
// Exemple de page composée avec LENA Studio : /b/exemple?demo&studio
if (new URLSearchParams(location.search).get('studio') !== null) {
  window.LENA_DEMO.site.sections = [
    { type: 'hero' },
    { type: 'countdown', data: { title: 'Soldes d’hiver : -20 % sur les montres', body: 'Jusqu’à dimanche minuit.', ends_at: new Date(Date.now() + 3 * 86400000 + 5 * 3600000).toISOString() } },
    { type: 'featured', data: { product: 'd1', title: 'Coup de cœur', body: 'Notre montre la plus vendue ce mois-ci, livrée dans son coffret.' } },
    { type: 'collections' },
    { type: 'products', data: { title: 'Toute la boutique' } },
    { type: 'banner', data: { title: 'Livraison partout en Tunisie', body: 'Vous payez en recevant le colis.', button: 'Commander', image: '/b/demo/cover.jpg' } },
    { type: 'text', data: { title: 'Notre histoire', body: 'Une petite boutique familiale de Sousse, ouverte en 2019.', align: 'center' } },
    { type: 'faq', data: { items: [{ q: 'Combien coûte la livraison ?', a: '10 DT partout en Tunisie.' }, { q: 'Puis-je retourner un produit ?', a: 'Oui, selon les conditions de la boutique et la loi.' }] } },
    { type: 'trust' },
    { type: 'about' },
  ];
}
// Boutique d'exemple pour les modèles « produit unique ».
(function () {
  var t = new URLSearchParams(location.search).get('t') || '';
  var D = window.LENA_DEMO;
  if (t === 'unique' || t === 'lancement') {
    D.name = 'Sono Plus';
    D.description = 'Un seul produit, choisi avec soin : le casque Sono Plus.';
    var p = D.products[4];
    p.name = 'Casque sans fil Sono Plus';
    p.images = ['/b/demo/casque.jpg', '/b/demo/casque-2.jpg', '/b/demo/casque-3.jpg'];
    p.description = 'Un son clair et puissant toute la journée. Réduction de bruit active, 30 heures d’autonomie et une recharge rapide : 10 minutes pour 3 heures d’écoute. Coussinets à mémoire de forme, pliable, livré avec son étui.';
    p.specs = [{ label: 'Autonomie', value: '30 h' }, { label: 'Bluetooth', value: '5.3' }, { label: 'Réduction de bruit', value: 'Active (ANC)' }, { label: 'Recharge', value: 'USB-C, rapide' }, { label: 'Poids', value: '250 g' }, { label: 'Garantie', value: '1 an' }];
    p.variants = [{ label: 'Noir' }, { label: 'Blanc' }, { label: 'Bleu nuit' }];
    D.collections = [];
    D.products = [p].concat(D.products.filter(function (x) { return x !== p; }).slice(0, 3));
  }
})();
