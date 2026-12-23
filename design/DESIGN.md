# phony. — Guide visuel pour Claude Code

**Édition 1.0 · iPhone · iOS 26 · SwiftUI · Apparence claire · Interface en anglais**

Phony est un carnet de premières découvertes musicales. La composition vient des éditions de partitions, la photographie des programmes de concert et les annotations du geste personnel du musicien. L’œuvre est l’unité de la collection. Une œuvre, une découverte, une appréciation facultative. Aucune distinction entre écoute partielle et complète. Aucun suivi des réécoutes, des interprètes ou des enregistrements.

## Commencer ici

1. Lire ce guide et [Tokens.json](Tokens.json). Ouvrir la [planche des quinze vues](References/Phony-15-Ensemble.png), puis la [séquence Add](References/Phony-15-Add.png).
2. Les numéros ci-dessous correspondent aux pages du [carnet iPhone](References/Phony-iPhone.pdf) et au préfixe des [PNG individuels](References/Screens). Les vues illustrent des états indépendants. Les noms, dates, notes, nombres et œuvres sont des exemples, jamais des valeurs à coder en dur.
3. Examiner le projet existant, ses modèles et ses composants avant toute modification. Réutiliser les identifiants canoniques et les données préparées. Garder les écrans fonctionnels existants pendant l'intégration. L’application n’a pas à lire les fichiers de référence à l’exécution.
4. Mettre au point les fondations puis Home et la feuille Add dans les previews. Comparer les captures aux références avant de décliner les composants ailleurs. Si une ancienne planche contredit cette édition, suivre cette édition.

**Décisions finales.** Icône A, encre bleue et papier ivoire. Quatre destinations et une action centrale. Add présente une feuille. Catalogue remplace Explore. Statistics montre la collection entière. Pas de sélecteur mensuel ou annuel. Les ouïes sont propres à Statistics. Cette livraison ne prescrit ni apparence sombre, ni Settings, ni détail des parcours de modification, suppression et gestion des données. Ne pas inventer ces écrans pour compléter la planche.

## 1. Navigation et feuille Add

Conserver la barre d’onglets système avec cinq positions visibles. Donner à chaque destination sa propre pile de navigation et préserver son défilement, ses filtres et sa sélection.

| Position | Libellé | Icône dans Assets/Tabs | Effet |
|---|---|---|---|
| 1 | Home | Home.svg | Accueil |
| 2 | Composers | Composers.svg | Galerie ou liste |
| 3 | Add | Add.svg | Ouvrir la feuille depuis le contexte actif |
| 4 | Catalogue | Catalogue.svg | Recherche et filtres |
| 5 | Library | Library.svg | Collection personnelle |

Adapter les SVG comme symboles monochromes. Le fond de sélection et les effets de verre appartiennent à iOS. Le crayon avec « + » est sanguine au repos. Conserver cette couleur lors de l’activation autant que le permettent les contrôles natifs. Les autres symboles sont encre au repos et bleus à la sélection. Les captures représentent l’intention graphique. Ne pas redessiner la barre flottante, le clavier, la barre d’état ou la Dynamic Island.

### Add · changement prioritaire

![La feuille Add entre au-dessus de Home puis affiche la recherche et la saisie](References/Phony-15-Add.png)

| Vue | Comportement |
|---|---|
| [20 · Entrée](References/Screens/20-Add-Transition.png) | Le contenu d’origine s’assombrit pendant que la feuille monte depuis le bas. C’est une image intermédiaire de l’animation, sans arrêt à mi-hauteur. |
| [03 · Recherche](References/Screens/03-Add-Search.png) | Une grande feuille ivoire avec poignée système, croix à gauche et titre centré « Add a Discovery ». Aucun bandeau phony. ni barre d’onglets dans la feuille. |
| [21 · Saisie initiale](References/Screens/21-New-Discovery-Default.png) | Sélectionner une œuvre ouvre « New Discovery » dans la pile interne de la même feuille. Le clavier se retire. Retour à gauche, Save à droite. |
| [10 · Exemple rempli](References/Screens/10-New-Discovery-Completed.png) | L’appréciation, le mouvement I, le concert et le commentaire illustrent des choix de l’utilisateur. Ne jamais les préremplir. |

**Modèle d’interaction proposé pour SwiftUI.** Séparer la destination active de l’état de présentation. Dans le binding de sélection de la barre, intercepter Add avant de modifier la destination. Si la feuille est déjà visible, ignorer le second déclenchement. Sinon, présenter une seule `.sheet(item:)` depuis le conteneur stable qui porte les onglets. Héberger une `NavigationStack` dans cette feuille, avec `.presentationDetents([.large])` et poignée visible. Utiliser une route de détail pour l’œuvre sélectionnée. Ne pas pousser la recherche dans la pile de l’onglet, créer un écran vide fugace ou empiler deux feuilles.

- Donner le focus au champ lorsque la recherche est présentée. Chercher titre et compositeur. Une ligne affiche titre puis compositeur et référence si disponible. La petite croix du champ efface la recherche. La grande croix ferme la feuille. Balayage vers le bas selon le comportement système.
- Un résultat déjà découvert porte le point et « Edit ». Le raccorder au parcours existant. Ne pas dupliquer la découverte.
- Dans New Discovery, Retour rétablit la recherche et sa position. Si la feuille part directement d’une œuvre connue, aller à la saisie avec une croix de fermeture. Les éventuelles protections contre les changements perdus suivent le comportement du projet.
- Date initiale « Today ». Toucher la date ouvre un sélecteur natif. La croix l’efface, puis « Add date » permet de la rétablir. « Heard in concert » est désactivé au départ. Commentaire, date, mouvements et appréciation sont facultatifs. Save fonctionne sans aucun de ces choix.
- Enregistrer une seule fois, actualiser la collection et fermer la feuille après succès. Rendre la main à l’onglet initial, au même niveau et à la même position. Conserver la saisie en cas d’échec et permettre une nouvelle tentative.

## 2. Couleurs et caractère

Valeurs sRGB. Les noms techniques, dimensions de départ et noms PostScript figurent dans [Tokens.json](Tokens.json). Les couleurs sont communes à toutes les vues.

| Rôle | Valeur | Usage |
|---|---|---|
| paper | `#F4F0E7` | Fond, feuilles, texte inversé sur bleu |
| blue | `#274653` | Bandeau, titres, actions, histogrammes et filets structurants |
| ink | `#292822` | Titres d’œuvres dans les listes, texte courant et notes |
| secondary | `#645F56` | Compléments, références de catalogue, dates secondaires |
| sanguine | `#A14F32` | Annotations, favori, point, crayon, geste de sélection |
| rule | `#C8C3B9` | Séparation légère sans information indispensable |
| control | `#E7E3DA` | Champ de recherche et fond du contrôle segmenté |
| progressTrack | `#DEDCD2` | Piste des œuvres essentielles |
| coverInk | `#203F4C` | Typographie sur couverture claire |

Contrastes calculés sur papier, à pleine opacité. Encre 12,99:1, bleu 8,85:1, secondaire 5,57:1 et sanguine 5,02:1. Le filet clair atteint seulement 1,54:1. Les libellés, les valeurs et les états fonctionnels doivent rester identifiables si ce filet disparaît. Ne pas réduire l’opacité des textes secondaires par défaut.

Le fond reste uni et mat. Pas de texture de papier, d’ombres sur les partitions, de dégradés, de tuiles statistiques ou de verre derrière le contenu. Les angles droits caractérisent les portraits, les couvertures et l’encadrement de la découverte du jour. Garder les arrondis des composants système.

### Typographie

Taille de départ en points, corps Dynamic Type standard, sur une largeur de 440 pt. Les chiffres de tracking sont des repères optiques à adapter à la taille réelle. Utiliser `Font.custom(_:size:relativeTo:)` et des métriques proportionnelles pour garder le texte redimensionnable.

| Élément | Fonte | Taille | Tracking |
|---|---|---:|---:|
| Signature | Wordmark.svg | 120 × 51 environ | inclus |
| Titre LIBRARY | Cormorant Garamond Regular | 51 | +3 |
| Grand titre de page | Lora Regular | 40 | −1,55 |
| Titre de la fiche œuvre | Lora Regular | 39 | −1,5 |
| Section | Lora Regular | 23,5 | −0,78 |
| Œuvre dans une liste | Lora Regular | 21 | −0,74 |
| Texte, mouvements, commentaires | Lora Regular | 17 | −0,35 |
| Prénom, attribution, tonalité | Lora Italic | 17,5 | −0,45 |
| Nom en capitales dans un index | Cormorant Garamond Bold | 19,8 | +0,34 |
| Libellé fonctionnel / métadonnée | Inter Regular | 17 / 14 | −0,3 / −0,25 |
| Appréciation / nombre personnel | Caveat Regular | 22 / 28 | 0 |
| Nombre principal de Statistics | Lora Regular | 72 | −3 |

Garder les contrôles, barres natives et alertes en police système. Inter reproduit le dessin des libellés des maquettes. Les noms des familles et des fichiers diffèrent des noms PostScript. Enregistrer les fichiers nécessaires dans la cible et vérifier les graisses avec une preview. Interdire la troncature des noms, titres et mouvements. En cas de manque de place, passer à la ligne, puis déplacer la métadonnée ou l’annotation en dessous. Réserver Caveat aux gestes courts, jamais à un commentaire long.

## 3. Grille et composants

- Référence de 440 × 956 pt. PNG à 2×. La hauteur du document 33 correspond au défilement entier. Ne pas imposer de hauteur d’écran fixe. Calculer les zones sûres sur le terminal.
- Marge courante de 23 pt à 440, environ 20 pt à 393 et 16 pt sur les plus petites largeurs. Point de départ proposé `clamp(16, 0.052 × largeur, 23)`. Échelle d’espacement de 4, 8, 12, 16, 20, 24, 32, 40 et 48 pt.
- **Masthead.** Bandeau bleu jusqu’au bord supérieur. Sous la zone sûre, environ 77 pt en grand et 47 pt en compact. Centrer la signature ivoire entre deux traits de 0,7 pt avec environ 20 pt d’air de chaque côté. Réduire la largeur de la signature de 120 à 77 pt au défilement. Les vues 01 et 30 donnent les deux extrêmes. Rien de cela dans une feuille.
- **SectionHeader.** Filet bleu de 0,75 à 1 pt, titre à gauche et éventuelle action alignée à droite. Sous-lignes à 0,5–0,75 pt. Le haut et le bas d’une fiche œuvre reprennent la bande bleue plus forte de 3 pt.
- **WorkRow.** Alignement à gauche. Titre puis détails connus sur une ligne ou plusieurs. Ligne de hauteur intrinsèque, souvent 66–86 pt. Une date en marge occupe environ 42–52 pt plus 14–16 pt de blanc. Jour en Lora 25, mois en capitales 11. Le trait vertical s’adapte à la hauteur du texte.
- **PortraitGrid.** Deux colonnes souples avec 14 pt de gouttière. Garder la place de l’index alphabétique si visible. Portraits carrés, recadrage centré sur les yeux, couleurs d’origine. Réutiliser les portraits des 220 compositeurs de la base. Si l’image manque réellement, préserver le nom et les dates dans l’espace réservé.
- **WorkCover.** Deux colonnes, largeur de 190 pt pour 440 pt d’écran, hauteur préférée 282 pt. Couverture typographique plane avec deux filets, nom, titre, référence et petit piano. Agrandir la ligne de la grille si nécessaire. Sur grande taille de texte, passer en colonne unique.
- **SearchField.** Hauteur initiale 46 pt, fond control, loupe et effacement natifs. **SegmentedControl.** Hauteur de toucher minimale 44 pt. Conserver la sélection accessible. Ne jamais répéter de contrôles décoratifs à droite des listes de Library.

## 4. Le vocabulaire personnel

| Signe | Emplacement et sens |
|---|---|
| Point sanguine, environ 8 pt | Œuvre déjà découverte dans une liste mixte. Dans une liste intégralement découverte, un rappel près du titre ou du compte suffit. |
| Étoile manuscrite | L’un des quatre compositeurs favoris, y compris dans la galerie et la fiche. |
| Cercle sur le chiffre romain | Mouvement favori. Ne dessiner aucun cercle pour les mouvements non sélectionnés. Les titres restent droits. |
| Crayon avec « + » | Add. Le crayon sans « + » désigne la modification. |
| Soulignement | Loved it et titre Journal, suivant les vues. |
| Ovale sanguine | Masterpiece et titre Masterpieces. |
| Deux ouïes | Uniquement Statistics, autour du titre, environ 38 pt de haut à 440 pt de largeur. |

**Appréciations.** Quatre niveaux subjectifs exactement, plus l’absence d’appréciation. Dans Add, mots imprimés en grille 2 × 2, séparés par des filets fins. Seul le choix actif devient manuscrit. Afficher « Not for me » et « Enjoyed it » sans ornement, « Loved it » souligné, « Masterpiece » entouré. La fiche œuvre garde le mot choisi près du compositeur. Dans les listes, réserver le mot manuscrit à Masterpiece. Unrated apparaît seulement quand il faut expliquer une distribution. Une œuvre sans note demeure découverte. Masterpieces est dérivé de la quatrième appréciation.

Les SVG de Marks représentent les gestes, séparés des libellés. Adapter le dessin à la taille réelle du mot avec une marge de 4 à 8 pt sans toucher aux lettres. Une rotation de 3 à 5° suffit aux gestes courts, toujours stable au défilement. Préserver le vrai texte pour la lecture et VoiceOver.

## 5. Parcours par écran

### Lancement et Home · 16, 17, 01, 30

- Au lancement, reprendre les aplats de la première vue, ivoire et haut bleu, sans attente volontaire. Le premier écran offre déjà une œuvre. « Add your first discovery » ouvre Add quand la bibliothèque est vide.
- La découverte du jour repose sur un tirage uniforme parmi les œuvres distinctes encore inconnues, indépendant des goûts. Conserver l’identifiant du jour et sa peinture pendant la journée locale, même après relance. Ne jamais tirer une œuvre déjà découverte. Si le catalogue est épuisé, ne pas recycler une œuvre connue.
- Le cadre ivoire laisse 15 pt autour de la composition bleue. « Today’s Discovery » et la date partagent le premier rang, puis filet, compositeur, signet To Listen, titre et détails. La peinture de la vue 01 occupe environ 410 × 249 pt. Afficher la légende ivoire sur bande bleue. L’action d’information ouvre l’œuvre entière, ses crédits et la source du musée.
- Puiser dans les 24 JPEG de [Art](Assets/Art/artworks.json). Garder la peinture indépendante du morceau. Mélanger sans remise avant de renouveler le cycle est une proposition. Référence visuelle de Home, Winslow Homer, *Mink Lake, Adirondacks*, identifiant `cma-132366`.
- « Recent Discoveries » mène à All Discoveries. Préserver la marge des dates, même pour une entrée sans date. Ne pas fabriquer une date d’écoute à partir de la date d’ajout.

### Composers et fiches · 02, 22, 06, 07, 08

La galerie est la vue initiale. La bascule liste/galerie conserve la recherche et « All Eras ». Montrer nom, dates et époque dans les deux modes. Sur la fiche, prénom en italique entre filets, nom bien visible et étoile conditionnelle. Portrait, extrait biographique sourcé, années, nationalité et époque si connus. Le compteur manuscrit représente les œuvres distinctes découvertes. Il ouvre My Discoveries.

Présenter Essential Works puis le renvoi vers All Works. Conserver les modes By Genre et A–Z, avec Other pour les œuvres non classées. Pas de champ de recherche supplémentaire dans All Works. My Discoveries permet By Date ou A–Z, regroupe les œuvres non datées en fin de vue chronologique sous « Undated ». Aucun journal d’écoutes répétées.

### Work · 09, 19, 23

Une fiche est une page de titre. Deux filets épais encadrent compositeur, appréciation éventuelle, titre, tonalité, opus ou référence et année disponibles. Vues 09 et 19 pour les titres sur une et deux lignes. Supprimer tout séparateur devenu orphelin. Les mouvements adoptent une colonne de chiffres romains et une colonne de textes, en défilement continu si nécessaire.

L’état non découvert affiche « Mark as Discovered » et « To Listen ». L’état découvert montre date éventuelle, concert et commentaire personnel en romain. La commande Edit conserve le comportement de l’application. Spotify et YouTube ouvrent une recherche externe composée du nom et du titre. Aucune lecture intégrée.

### Catalogue · 04, 24, 25

Un seul champ pour les compositeurs et les œuvres. Filtres Form, Instrument, Era, Genre, Composer, puis statut All, Discovered ou Undiscovered. Intersecter les familles de critères. Une ligne active affiche la sélection en italique avec effacement. Reset rétablit les valeurs initiales. Le bouton bleu rectangulaire à filet intérieur mesure environ 62 pt de haut et conserve toujours le texte **Open the Catalogue**.

Résultats regroupables par compositeur, filtres réouvrables et recherche conservée au retour. Pour les combinaisons sans titre naturel, utiliser « Catalogue » avec les critères visibles. Un résultat vide propose de réviser les filtres. Exemples de contrôle, tous les concertos pour violoncelle et les symphonies romantiques non découvertes.

### Library · 05, 26

Cadre fin interrompu par le prénom possessif en Caveat et le compte d’œuvres et de compositeurs distincts. Garder « LIBRARY » centré en capitales espacées. Si le prénom n’est pas défini, laisser le titre seul. Ne pas reprendre le prénom d’exemple comme valeur par défaut.

Favorite Composers affiche quatre portraits en bloc 2 × 2 avec fins filets entre clichés, noms sur les côtés, crayon à droite. Les deux modes Manual et Most Discovered sont illustrés en vue 26. Compter les œuvres distinctes. Ne pas ajouter de compte sous chaque portrait. Laisser les emplacements absents discrets.

Masterpieces présente trois dos de partitions au maximum. Le total renvoie à la collection entière. Terminer par To Listen, All Discoveries, Journal et Statistics dans une table à chiffres romains, sans chevrons. Si la collection est vide, préserver les entrées utiles, masquer les exemples et proposer Add.

### Masterpieces et To Listen · 11, 12, 27, 31, 32

La grille des chefs-d’œuvre adopte la palette bleue et paille. To Listen emploie des dos étroits, un chiffre romain indiquant le rang, compositeur, titre et référence. Modes Date added, Composer et Title. Recalculer le rang après le tri. Les couleurs ne codent ni la note, ni le genre, ni une époque.

| Papier | Fond | Encre |
|---|---|---|
| Bleu grisé | #B6CAD3 | #203F4C |
| Bleu profond | #274653 | #F4F0E7 |
| Paille | #E5CB94 | #203F4C |
| Brume | #D5DFE0 | #203F4C |
| Ivoire soutenu | #EAE5D9 | #203F4C |

Pour une première intégration simple, employer `coverSequence` de Tokens.json en boucle par position de présentation. Cette proposition ne demande aucune donnée de couleur persistante. Un dos dans Library peut donc différer d’une couverture après tri. Conserver une règle stable existante si le projet en possède déjà une. Aucune palette verte dans cette édition.

### All Discoveries et Journal · 13, 28, 14, 18, 29

All Discoveries inclut chaque œuvre découverte exactement une fois, datée ou non. Garder recherche et regroupement par compositeur. Le Journal ne contient que les découvertes datées, dans l’ordre antéchronologique. Séparer les dates dans la marge. Une date peut réunir plusieurs œuvres. Afficher simplement les commentaires présents, avec un guillemet sanguine.

La date ouvre le programme de la journée. La vue 18 illustre deux œuvres entendues en concert le 12 décembre. Faire apparaître « In concert » uniquement pour les entrées concernées. En cas de journée mixte, garder la distinction. Ne pas inventer d’interprètes, de lieu ou de détails du concert.

### Statistics · 15, 33, 34, 35

Une seule page défilante, sur toute la collection. Le périmètre All time est implicite. Ne pas réintroduire de sélecteur. La vue 15 montre le haut de page, la 33 le défilement complet.

1. Total des œuvres découvertes distinctes, y compris sans date, en grand entre deux filets.
2. Activity montre le mois courant et les onze mois précédents, dans l’ordre chronologique local. Utiliser uniquement les dates de découverte. Zéro pour un mois sans donnée datée. Afficher « X undated » si X est positif. Une date antérieure à la fenêtre reste dans le total. La somme des barres peut donc différer du total moins X.
3. Top 5 Composers par nombre d’œuvres distinctes découvertes. Afficher le portrait et le total manuscrit. Fraction et progression égales à l’intersection des découvertes avec les œuvres essentielles du compositeur divisée par son corpus essentiel. Masquer la progression si le dénominateur est nul. Utiliser la définition des essentielles du catalogue.
4. Musical eras dans l’ordre historique, puis Genres. Une barre pleine par valeur, zéro à gauche, même échelle dans une section, compte à droite. Une seule catégorie principale par œuvre dans chaque distribution. Ne pas imputer des métadonnées manquantes.
5. Ratings présente les quatre appréciations et Unrated. Conserver Loved it souligné et Masterpiece entouré. La somme des cinq comptes doit égaler le total.
6. Si les données suffisent, montrer In concert, Solo instruments et Most common key parmi Loved it et Masterpiece. Compter des œuvres, jamais des réécoutes. Masquer les sections non fiables. Sans nationalités, séries de jours ou badges.

Pour peu d’œuvres, afficher uniquement les compositeurs et catégories représentés. Pour zéro, conserver le titre, le 0 et « Add a discovery » qui ouvre la feuille. Ne pas montrer de graphiques fictifs.

## 6. Ressources et mise en œuvre

| Chemin relatif | Fonction |
|---|---|
| [Assets/Brand](Assets/Brand) | AppIcon.png carré opaque de 1024 px, copie vectorielle, premier plan PianoForeground.svg pour Icon Composer et deux signatures vectorielles |
| [Assets/Tabs](Assets/Tabs) | Cinq formes monochromes à teinter, dont la loupe avec note |
| [Assets/Marks](Assets/Marks) | Huit tracés, dont les deux ouïes, l’ovale, le signe de mouvement et le point |
| [Assets/Fonts](Assets/Fonts) | Sept fichiers TTF et leurs licences par famille |
| [Assets/Art](Assets/Art) | 24 tableaux, métadonnées, crédits, liens et textes alternatifs |
| [Tokens.json](Tokens.json) | Paramètres de référence à intégrer aux constantes existantes |

L’icône A réemploie le tracé musical Bravura `dynamicPiano` U+E520 de l’étude 02. La largeur du signe est 60 % du carré, centrée optiquement à 49,4 % et 51,8 %. Le fond est bleu et le signe ivoire. Ne pas dessiner de masque, encadrement ou point final. Nom d’app « Phony ». La signature intérieure « phony. » est reconstruite en courbes de Cormorant Garamond. Vérifier le rendu face à la vue 01. Les SVG sont des sources graphiques, pas un catalogue Xcode compilé.

Les portraits sont fournis par la base du projet. Les photos des maquettes servent de référence de cadrage. Le paquet n’embarque pas la base des 25 000 œuvres. Les images du musée sont celles du lot déjà sélectionné. Consulter [la notice](Assets/Art/README.txt) et conserver les crédits dans l’écran d’information. [Sources graphiques](CREDITS.md).

**Choix pratiques à confirmer sur le projet.** À défaut d’une règle existante, présenter les trois dernières entrées devenues Masterpiece. Si la découverte du jour est enregistrée pendant la journée, garder son identité jusqu’au lendemain et afficher son état découvert. Ces conventions évitent un changement inattendu des contenus. Elles restent des propositions techniques, tout comme la rotation des couleurs et le mélange des images.

## 7. Accessibilité et contrôle des previews

- Prévoir des cibles de 44 × 44 pt minimum pour les petites commandes, y compris crayon, date, favoris, retour et remise à zéro. Les formes imprimées restent fines, les surfaces de toucher sont plus grandes.
- Vérifier Dynamic Type jusqu’aux tailles d’accessibilité. Déplacer étiquettes, références et annotations sur des lignes séparées. Faire passer les grilles, le choix des notes et les filtres en pile si nécessaire. Pour Statistics, retirer les ouïes si elles empiètent sur le titre. Aucun texte clé réduit jusqu’à devenir illisible.
- VoiceOver lit le titre, le compositeur, la référence et l’état ensemble. Exemples « Cello Concerto, Edward Elgar, Opus 85, discovered, Masterpiece » et « Movement 1, Adagio – Moderato, favorite ». Marquer les boutons sélectionnés, fournir une autre description textuelle pour les graphiques et ignorer les traits, la signature répétée et les ouïes. Libellé de Add « Add a discovery ». Rétablir le focus sur le déclencheur à la fermeture.
- Aucune information portée uniquement par la couleur. Accompagner les progressions de nombres. Utiliser les préférences système de réduction des animations, de transparence et d’augmentation du contraste. Respecter les zones sûres et le clavier, y compris en défilement.

| Vérification | Critère de réussite |
|---|---|
| Largeurs 375, 393 et 440 pt | Le titre long de la vue 19 et les compositeurs longs restent entiers. Aucun conflit avec la barre inférieure. |
| Add depuis une recherche filtrée | Aucun changement d’onglet. Une feuille. Retour conserve la requête. Save ou fermeture retrouve le filtre et le défilement. |
| Enregistrement sans date ni note | Une œuvre de plus dans All Discoveries et Statistics, aucune dans Journal ni dans l’histogramme. |
| Enregistrement d’une œuvre connue | Aucun doublon avec une autre référence ou un titre alternatif. |
| Œuvre incomplète | Masquer les champs vides, leurs séparateurs et le bloc Movements si nécessaire. Aucun « N/A » ou « Unknown ». |
| Jour de concert | Les deux entrées du 12 décembre sont accessibles par la même date. |
| États limites | Vérifier une collection vide, deux découvertes dont une sans date, une collection ancienne et un catalogue entièrement découvert. |
| Accessibilité | Le parcours complet Add → œuvre → Save fonctionne avec VoiceOver et grands caractères. |

À tester dans Xcode et sur appareil. Les documents joints sont des références visuelles, pas des captures d’un binaire exécuté.

### Documentation Apple utile

[TabView](https://developer.apple.com/documentation/swiftui/tabview) · [NavigationStack](https://developer.apple.com/documentation/swiftui/navigationstack) · [Présentation de la feuille](https://developer.apple.com/documentation/swiftui/view/presentationdetents%28_%3A%29) · [Corps relatif](https://developer.apple.com/documentation/swiftui/font/custom%28_%3Asize%3Arelativeto%3A%29) · [Icon Composer](https://developer.apple.com/icon-composer/) · [Lancement](https://developer.apple.com/design/human-interface-guidelines/launching)
