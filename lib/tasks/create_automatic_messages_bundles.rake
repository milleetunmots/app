# One-shot, exécutée en production le 03/12/2026 (les valeurs de l'ENV sont figées dans les textes).
namespace :text_messages_bundles do
  desc 'Create one TextMessagesBundle per automatic message, from the texts currently in the code'
  task create_automatic_messages: :environment do
    missing_form_ids = %w[UPDATING_ADDRESS_TYPEFORM_ID UPSTREAM_ADDRESS_UPDATING_TYPEFORM_ID].select { |name| ENV[name].blank? }
    if missing_form_ids.any?
      puts "Arrêt : identifiant(s) de formulaire Typeform absent(s) de l'environnement : #{missing_form_ids.join(', ')}. Rien n'a été créé."
      exit 1
    end

    instagram_invitation = 'etrouvez sur Instagram nos idées d’activités et nos conseils pour occuper {PRENOM_ENFANT}, abonnez-vous ! ' \
                           "#{ENV['INSTAGRAM_LINK']}"

    disengagement = "Bonjour,\n{PRENOM_ACCOMPAGNANTE} a essayé de vous appeler plusieurs fois mais n'a pas réussi à discuter avec vous. " \
                    "Avec 1001mots, quand on n'arrive pas à échanger, l'accompagnement se termine pour que d'autres familles en profitent. " \
                    "Les livres et SMS vont donc s'arrêter bientôt.\nMerci d'avoir participé à ce programme. On vous souhaite de beaux " \
                    "moments avec {PRENOM_ENFANT} !\nEt si vous avez encore 1 minute, dites-nous ici ce que vous avez pensé de 1001mots : " \
                    "{URL}\nL'équipe 1001mots"
    scheduled_call_reminder = "1001mots : Rappel de RDV\nBonjour,\nVous avez RDV %<day>s avec {PRENOM_ACCOMPAGNANTE}, votre accompagnante. " \
                              'Elle vous appellera vers {RDV_CALENDLY_SCHEDULED_AT_HOUR} sur votre numéro.%<delay>s Pensez à enregistrer ' \
                              "son numéro pour ne pas manquer l’appel : {NUMERO_AIRCALL_ACCOMPAGNANTE}.\nSi vous n'êtes plus disponible, " \
                              "annulez le rdv ici : {RDV_CALENDLY_CANCEL_URL}\nA bientôt !"
    later_calls_warning = "Bonjour,\n{PRENOM_ACCOMPAGNANTE}, de l'association 1001mots, a essayé de vous appeler plusieurs fois, mais vous n'étiez " \
                          "pas disponible. C'est dommage, parce que c'est super important pour adapter nos astuces à votre famille. Elle vous " \
                          "rappellera dans %<delay>s.\nSi elle n'arrive pas à vous parler au téléphone, l'accompagnement s'arrêtera " \
                          "automatiquement et vous n'allez plus recevoir de livres ni de SMS :(\nA bientôt !\n%<signature>s"

    call_goals_reminder = "Bonjour\nVoici un rappel de votre petite mission 1001mots :\n{PETITE_MISSION}\nEt pour me raconter comment ça c'est passé, " \
                          "c'est ici :\n{LIEN_SUIVI_PETITE_MISSION}\n%<closing>s"

    texts = {
      "Annonce d'arrêt (2 KO)" => disengagement,
      "Annonce d'arrêt (2 KO) — fratrie" => disengagement.sub('{PRENOM_ENFANT}', 'vos enfants'),
      'Après 1er KO · Appel 0' =>
        "Bonjour,\n{PRENOM_ACCOMPAGNANTE}, de l'association 1001mots, a essayé de vous appeler plusieurs fois. C’est dommage que vous " \
        "n'ayez pas pu discuter avec elle, parce que c’est super important pour adapter nos astuces à votre famille. Dans 2 semaines, " \
        'vous allez recevoir le 1er livre pour {PRENOM_ENFANT}. {PRENOM_ACCOMPAGNANTE} vous appellera ensuite pour en parler avec ' \
        "vous.\nSi elle n'arrive pas à vous parler au téléphone, l'accompagnement s'arrêtera automatiquement et vous n'allez plus " \
        "recevoir de livres ni de SMS :( Pensez à enregistrer son numéro {NUMERO_AIRCALL_ACCOMPAGNANTE}\nA bientôt !\nL’équipe 1001mots",
      'Après 1er KO · Appel 1' => format(later_calls_warning, delay: 'quelques semaines', signature: "L'équipe 1001mots"),
      'Après 1er KO · Appel 2' => format(later_calls_warning, delay: '3 mois', signature: 'L’équipe 1001mots'),
      'Arrêt · Famille pose problème / Inscrite sans accord / Ne veut pas du programme / Pratiques très avancées' =>
        "Bonjour, Votre accompagnement 1001mots s'arrête. Pour des raisons techniques, vous allez recevoir encore quelques SMS, " \
        "répondez STOP si vous voulez les arrêter.\nSi vous avez quelques minutes pour nous faire un retour sur 1001mots, ce serait " \
        'très utile : {URL}',
      'Arrêt · Pas assez francophone' =>
        '1001mots : Bonjour, votre accompagnement s’arrête. Nous sommes désolés de ne pas pouvoir vous accompagner dans votre ' \
        "langue...\nVoici une playlist Youtube de vidéos dans plein de langues, il y aura peut-être la vôtre : " \
        'https://www.youtube.com/@papotoparentalitepourtous7726/playlists',
      'Arrêt · Professionnel·le de santé qui teste' =>
        "1001mots: Merci de l'intérêt que vous portez à l'association ! Le programme est réservé aux familles adressées par nos " \
        "partenaires, nous devons donc mettre fin à l’accompagnement.\nSi vous êtes un.e professionnel de PMI, écrivez-nous à " \
        'l’adresse pmi@1001mots.org.',
      "Bienvenue (hors période d'été)" =>
        "Bonjour, merci pour votre inscription à l'accompagnement de l'association 1001mots. Bienvenue, ça va bientôt démarrer !\nL'équipe 1001mots",
      "Bienvenue (période d'été)" =>
        "Bonjour, merci pour votre inscription à l'accompagnement de l'association 1001mots ! Pendant l'été, nous faisons une petite pause dans " \
        "les accompagnements. Vous allez recevoir les premiers livres et conseils à la rentrée. A bientôt !\nL'équipe 1001mots",
      'Confirmation de RDV' =>
        "1001mots : Confirmation de RDV\nBonjour,\nVous avez RDV le {SCHEDULED_AT_DATE} avec {PRENOM_ACCOMPAGNANTE}, votre accompagnante " \
        '1001mots. Elle vous appellera vers {RDV_CALENDLY_SCHEDULED_AT_HOUR} sur votre numéro.' \
        "\nL'appel durera environ 20 minutes. Pensez à enregistrer son numéro pour ne pas manquer l'appel : {NUMERO_AIRCALL_ACCOMPAGNANTE}." \
        "\nSi vous n’êtes plus disponible, annulez le rdv ici : {RDV_CALENDLY_CANCEL_URL}\nA bientôt !",
      "Demande de vérification d'adresse (PND)" =>
        "1001mots : Vous n'avez pas reçu votre dernier livre ? Vérifiez votre adresse sur ce lien : {URL}",
      'Démarrage tardif' =>
        '1001mots : En raison d’un grand nombre de demandes, vous recevrez nos livres et conseils dans environ 2 mois. Pas d’inquiétude, ' \
        "c'est normal si vous avez moins de nouvelles de nous d'ici là. A bientôt!",
      # Recopié : charger Child::SendEvalMessageService exige les identifiants Google (GOOGLE_CREADENTIALS_JSON).
      "Fin d'accompagnement, étude eval" =>
        "1001mots : L'accompagnement de {PRENOM_ENFANT} est maintenant terminé. Vous avez AIMÉ les livres et les conseils ? Alors vous " \
        'pouvez nous AIDER à votre tour : PARTICIPEZ à notre grande ETUDE sur le langage des bébés ! Cliquez ici pour en savoir plus : ' \
        '{LIEN_ETUDE_EVAL}',
      'Fin du programme' =>
        "C'est maintenant la fin des SMS et des livres 1001mots pour {PRENOM_ENFANT}. Nous espérons que ça vous a apporté des idées et de " \
        'la confiance en vous en tant que parent ! Pour retrouver plein d’autres conseils RDV sur cette page {URL}. Je vous souhaite une ' \
        'bonne continuation et plein de beaux moments avec votre enfant !',
      "Fin du programme (l'enfant a 3 ans)" =>
        "C'est la fin des SMS et des livres 1001mots pour votre enfant de 3 ans. Nous espérons que ça vous a apporté des idées et de la " \
        'confiance en vous en tant que parent ! Pour retrouver plein d’autres conseils RDV sur cette page {URL}. Je vous souhaite une bonne ' \
        'continuation et plein de beaux moments avec votre enfant !',
      'Garder le lien sur Instagram' =>
        "1001mots vous manque ? Suivez-nous sur Instagram pour plus d’idées d’activités et de conseils : #{ENV['INSTAGRAM_LINK']}",
      'Inscription confirmée (eval25)' =>
        "1001mots : Bonjour, votre inscription au programme 1001mots est confirmée. L'accompagnement va bientôt démarrer. A bientôt !",
      'Invitation à choisir le prochain thème' =>
        '1001mots : Cliquez sur le lien pour choisir votre prochain thème pour {PRENOM_ENFANT} et recevoir un nouveau livre. ' \
        'Attention dans {DELAI_CHOIX_THEME}, nous choisirons à votre place ! {LIEN_CHOIX_THEME}',
      'Invitation à remplir le questionnaire' =>
        "Bonjour,\nMerci pour votre inscription à l’accompagnement de l’association 1001mots !\nPour que les livres et les conseils soient " \
        'adaptés à {PRENOMS_ENFANTS}, vous pouvez remplir ce rapide questionnaire ? (3 minutes) Merci beaucoup ! ' \
        "{LIEN_QUESTIONNAIRE}\nL’équipe 1001mots",
      'Invitation à suivre Instagram' => "1001mots : En attendant que votre accompagnement 1001mots commence, r#{instagram_invitation}",
      'Invitation à suivre Instagram (CAF)' => "1001mots : R#{instagram_invitation}",
      'Message de non-accompagnement' =>
        "1001mots : Bonjour ! Suite à votre demande d'inscription, nous regrettons de ne pas pouvoir accompagner votre enfant. Les places " \
        'sont limitées et attribuées selon des critères spécifiques. Toutefois, nous avons préparé un ensemble de conseils qui peuvent aider ' \
        'votre enfant à développer son langage. Vous les trouverez ici : {URL}',
      'Messages aux familles bilingues (J0)' =>
        "Si vous parlez une autre langue que le français à la maison, c'est une chance pour votre enfant ! Sentez-vous libre de parler " \
        "dans VOTRE LANGUE si vous êtes plus à l'aise, l'important c'est de lui parler souvent !",
      'Messages aux familles bilingues (J+7)' =>
        "Un enfant qui entend d'autres langues que le français à la maison n'aura pas de retard de langage et apprendra le français le " \
        'moment venu. Il peut mélanger plusieurs langues mais ne les confond pas. Je vous en dis plus dans cette vidéo ! {URL}',
      'Messages aux familles bilingues (J+14)' =>
        "La maman d'Hanaé, qui parle le créole avec sa fille, témoigne : \"N'hésitez pas à partager ce que vous êtes, et ce que ses " \
        'grands-parents sont, vos valeurs, en parlant vos langues maternelles, pour savoir d\'où l\'on vient et pour pouvoir avancer au ' \
        'mieux dans le futur." Et chez vous, quelle langue parlez-vous avec votre enfant ?',
      'Numéro qui ne reçoit pas de SMS' =>
        "1001mots: Ce numéro ne peut pas recevoir de SMS. Pour nous contacter, merci d'envoyer vos messages directement à " \
        '{PRENOM_ACCOMPAGNANTE} au {NUMERO_AIRCALL_ACCOMPAGNANTE}. Merci!',
      'Rappel de petite mission — 2 semaines' => format(call_goals_reminder, closing: 'À bientôt :)'),
      'Rappel de petite mission — appel 0' =>
        "1001mots: Je n'ai pas réussi à vous joindre cette fois-ci, tant pis! Voici un rappel de votre petite mission de la dernière " \
        "fois:\n{PETITE_MISSION}\nVous pouvez me dire si vous avez essayé en cliquant sur ce lien:\n{LIEN_SUIVI_PETITE_MISSION}\nÀ bientôt!",
      'Rappel de petite mission — appel 3' => format(call_goals_reminder, closing: 'Bonne journée :)'),
      'Rappel de RDV — jour J (~2h avant)' =>
        format(scheduled_call_reminder, day: 'aujourd’hui', delay: ' Elle aura peut-être quelques minutes d’avance ou de retard.'),
      'Rappel de RDV — la veille (J-1)' => format(scheduled_call_reminder, day: 'demain', delay: ''),
      'Relance de dernière chance' =>
        '1001mots : dernière chance pour choisir votre prochain thème pour que {PRENOM_ENFANT} reçoive son prochain livre ! {LIEN_CHOIX_THEME}',
      'Relance du choix de thème' =>
        '1001mots : pour recevoir le prochain livre de 1001mots pour {PRENOM_ENFANT}, n\'oubliez pas de choisir votre thème en cliquant sur ' \
        'ce lien avant minuit : {LIEN_CHOIX_THEME}',
      'Repêchage après annulation de RDV' =>
        "1001mots : Bonjour, vous venez d’annuler votre RDV avec {PRENOM_ACCOMPAGNANTE}.\nVous pouvez choisir un autre créneau pour lui " \
        "parler ici : {CALENDLY_LINK}\nA bientôt !",
      "Vérification de l'adresse" =>
        "1001mots : Bonjour, nous allons bientôt envoyer un livre pour {PRENOM_ENFANT}. Nous allons l'envoyer à l'adresse suivante : " \
        "\n{PARENT_ADDRESS}\nSi l'adresse postale ou le nom sur la boîte aux lettres ne sont pas bons, merci de les modifier ici : {URL}",
      "Vérification de l'adresse pour le livre offert par un partenaire" =>
        "1001mots : Bonjour,\nVotre accompagnement avec 1001mots est fini ou sera bientôt fini. Mais un de nos partenaires tient à vous offrir " \
        "un dernier livre, récolté auprès de parents d'enfants plus grands, qui ont eu envie de partager les livres qu'ils ont aimés à l'âge " \
        "de {PRENOM_ENFANT}.\nNous allons l'envoyer à l'adresse suivante :\n{PARENT_ADDRESS}\nSi l'adresse postale ou le nom sur la boîte " \
        'aux lettres ne sont pas bons, merci de les modifier ici : {URL}'
    }

    keys = {
      "Annonce d'arrêt (2 KO)" => 'annonce_arret_deux_ko',
      "Annonce d'arrêt (2 KO) — fratrie" => 'annonce_arret_deux_ko_fratrie',
      'Après 1er KO · Appel 0' => 'apres_premier_ko_appel0',
      'Après 1er KO · Appel 1' => 'apres_premier_ko_appel1',
      'Après 1er KO · Appel 2' => 'apres_premier_ko_appel2',
      'Arrêt · Famille pose problème / Inscrite sans accord / Ne veut pas du programme / Pratiques très avancées' => 'arret_accompagnement',
      'Arrêt · Pas assez francophone' => 'arret_barriere_langue',
      'Arrêt · Professionnel·le de santé qui teste' => 'arret_professionnel_sante',
      "Bienvenue (hors période d'été)" => 'bienvenue',
      "Bienvenue (période d'été)" => 'bienvenue_ete',
      'Confirmation de RDV' => 'confirmation_rdv',
      "Demande de vérification d'adresse (PND)" => 'verification_adresse_pnd',
      'Démarrage tardif' => 'demarrage_tardif',
      "Fin d'accompagnement, étude eval" => 'eval_fin_accompagnement',
      'Fin du programme' => 'fin_programme',
      "Fin du programme (l'enfant a 3 ans)" => 'fin_programme_trois_ans',
      'Garder le lien sur Instagram' => 'instagram_fin_programme',
      'Inscription confirmée (eval25)' => 'inscription_confirmee_eval25',
      'Invitation à choisir le prochain thème' => 'invitation_choix_theme',
      'Invitation à remplir le questionnaire' => 'invitation_questionnaire',
      'Invitation à suivre Instagram' => 'invitation_instagram',
      'Invitation à suivre Instagram (CAF)' => 'invitation_instagram_caf',
      'Message de non-accompagnement' => 'non_accompagnement',
      'Messages aux familles bilingues (J0)' => 'bilingues_j0',
      'Messages aux familles bilingues (J+7)' => 'bilingues_j7',
      'Messages aux familles bilingues (J+14)' => 'bilingues_j14',
      'Numéro qui ne reçoit pas de SMS' => 'numero_sans_sms',
      'Rappel de petite mission — 2 semaines' => 'rappel_mission_deux_semaines',
      'Rappel de petite mission — appel 0' => 'rappel_mission_appel0',
      'Rappel de petite mission — appel 3' => 'rappel_mission_appel3',
      'Rappel de RDV — jour J (~2h avant)' => 'rappel_rdv_jour_j',
      'Rappel de RDV — la veille (J-1)' => 'rappel_rdv_veille',
      'Relance de dernière chance' => 'relance_derniere_chance',
      'Relance du choix de thème' => 'relance_choix_theme',
      'Repêchage après annulation de RDV' => 'repechage_annulation_rdv',
      "Vérification de l'adresse" => 'verification_adresse',
      "Vérification de l'adresse pour le livre offert par un partenaire" => 'verification_adresse_livre_partenaire'
    }

    end_of_support_page = Medium.find_by(
      url: 'https://magical-bull-428.notion.site/C-est-la-fin-des-SMS-et-des-livres-1001mots-2826d144b6b04e658f4ea090529fb708?pvs=4'
    )
    links = {
      'Fin du programme' => end_of_support_page,
      "Fin du programme (l'enfant a 3 ans)" => end_of_support_page,
      'Message de non-accompagnement' => Media::Form.find_by(name: 'Lien - non accompagnement'),
      'Messages aux familles bilingues (J+7)' => Medium.find_by(name: 'URLrecFSkjakLY8MWEvG')
    }

    typeform_form_ids = {
      'annonce_arret_deux_ko' => 'fysdS3Sd',
      'annonce_arret_deux_ko_fratrie' => 'fysdS3Sd',
      'arret_accompagnement' => 'oy3wjinA',
      'verification_adresse_pnd' => ENV.fetch('UPDATING_ADDRESS_TYPEFORM_ID', nil),
      'verification_adresse' => ENV.fetch('UPSTREAM_ADDRESS_UPDATING_TYPEFORM_ID', nil),
      'verification_adresse_livre_partenaire' => 'IDpRjIqI'
    }
    typeform_forms = typeform_form_ids.transform_values do |form_id|
      url = "https://form.typeform.com/to/#{form_id}"
      Medium.kept.find_by(url: url) || Media::Form.create!(name: "Formulaire Typeform #{form_id}", url: url)
    end
    raw_typeform_link = %r{https://form\.typeform\.com/to/\w+(#\S*)?}

    created = []
    keyed = []
    rewritten = []
    skipped = []
    texts.each do |name, body|
      key = keys.fetch(name)
      existing = Media::TextMessagesBundle.find_by(key: key) || Media::TextMessagesBundle.kept.find_by(name: name)

      if existing.nil?
        puts "Lien introuvable pour « #{name} »" if links.key?(name) && links[name].nil?
        link = links[name] || typeform_forms[key]
        bundle = Media::TextMessagesBundle.create!(name: name, key: key, body1: body.strip, link1: link, tag_list: ['message automatique'])
        created << name
        puts "Créé : #{name} (##{bundle.id})"
        next
      end

      if existing.key.blank?
        existing.update_column(:key, key)
        keyed << name
        puts "Clé posée : #{name} (##{existing.id})"
      end
      if typeform_forms.key?(key) && existing.body1.to_s.match?(raw_typeform_link)
        existing.update!(body1: existing.body1.gsub(raw_typeform_link, '{URL}'), link1: typeform_forms[key])
        rewritten << name
        puts "Lien Typeform remplacé par {URL} : #{name} (##{existing.id})"
      end
      skipped << name unless keyed.include?(name) || rewritten.include?(name)
    end

    skipped.each { |name| puts "Déjà présent, ignoré : #{name}" }
    puts "#{created.size} trio(s) créé(s), #{keyed.size} clé(s) posée(s), #{rewritten.size} lien(s) Typeform remplacé(s), " \
         "#{skipped.size} ignoré(s) sur #{texts.size}."
  end
end
