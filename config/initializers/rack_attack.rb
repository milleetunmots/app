# Jusqu'ici rack-attack utilisait Rails.cache, soit :null_store en test : le
# throttle des webhooks Spot Hit ci-dessous ne comptait donc jamais. Le store
# dédié le rend actif et ferait échouer les specs qui enchaînent les requêtes.
Rack::Attack.enabled = !Rails.env.test?

# Store dédié à rack-attack : compteurs partagés entre workers Puma / serveurs.
# On ne modifie PAS config.cache_store global.
Rack::Attack.cache.store =
  if ENV['REDIS_URL'].present?
    ActiveSupport::Cache::RedisCacheStore.new(
      url: ENV['REDIS_URL'],
      namespace: 'rack_attack',
      error_handler: ->(method:, returning:, exception:) { Rails.logger.warn("[rack-attack] cache error: #{exception.class}") } # rubocop:disable Lint/UnusedBlockArgument
    )
  else
    ActiveSupport::Cache::MemoryStore.new
  end

# La route Devise est `POST /admin/login(.:format)` : comparer le chemin exact
# laisserait `/admin/login.json` (ou un slash final) contourner le throttle.
login_path_prefix = '/admin/login'

# Throttle du login par IP : 15 tentatives / 60 s.
# Le compteur inclut les connexions réussies (le middleware s'exécute avant
# Rails et ignore l'issue du login) et une IP est partagée par tout un bureau
# ou tout un opérateur mobile : le seuil doit rester loin de l'usage normal.
# La vraie protection par compte est le throttle login/email ci-dessous.
Rack::Attack.throttle('login/ip', limit: 15, period: 60) do |request|
  request.ip if request.post? && request.path.start_with?(login_path_prefix)
end

# Throttle du login par email : protège un compte ciblé depuis plusieurs IP.
Rack::Attack.throttle('login/email', limit: 5, period: 60) do |request|
  if request.post? && request.path.start_with?(login_path_prefix)
    email = request.params.dig('admin_user', 'email')
    email.to_s.downcase.strip.presence
  end
end

# Throttle de la double authentification : couvre la vérification du code et
# son renvoi. Le modèle limite déjà à 5 tentatives par code et 1 renvoi par
# minute ; cette règle borne l'attaquant qui enchaînerait les sessions en
# attente pour multiplier les essais.
Rack::Attack.throttle('two_factor/ip', limit: 10, period: 60) do |request|
  request.ip if request.post? && request.path.start_with?('/admin/two_factor')
end

# Réponse renvoyée quand une limite est atteinte : la page d'erreur commune (429).
Rack::Attack.throttled_responder = ->(request) do
  retry_after = (request.env['rack.attack.match_data'] || {})[:period]
  ErrorPage.response(429, 'Retry-After' => retry_after.to_s)
end

spot_hit_webhook_ips = -> { ENV.fetch('SPOT_HIT_WEBHOOK_IPS', '').split(',').map(&:strip).reject(&:empty?) }

# Spot-Hit ne renvoie jamais un webhook refusé : seules les adresses hors de sa liste sont plafonnées, et aucune sans liste.
Rack::Attack.throttle('limit webhooks', limit: 3, period: 1) do |request|
  next unless request.path.start_with?('/spot_hit/')

  allowed_ips = spot_hit_webhook_ips.call
  request.ip if allowed_ips.any? && allowed_ips.exclude?(request.ip)
end

# Lire d'abord purge une clé expirée, que MemoryStore#write(unless_exist:) prendrait encore pour présente.
webhook_alert_due = ->(ip) do
  key = "webhook_alert:#{ip}"
  Rack::Attack.cache.store.read(key).nil? && Rack::Attack.cache.store.write(key, true, expires_in: 1.hour, unless_exist: true)
end

# Sans trace, impossible de savoir si une limite se déclenche réellement.
ActiveSupport::Notifications.subscribe('throttle.rack_attack') do |_name, _start, _finish, _id, payload|
  request = payload[:request]
  rule = request.env['rack.attack.matched']
  Rails.logger.warn(
    "[rack-attack] throttled rule=#{rule} " \
    "path=#{request.path} ip=#{request.ip}"
  )

  if rule.to_s.start_with?('login/')
    Rollbar.warning('Rack::Attack throttle triggered', rule: rule, path: request.path, ip: request.ip)
  elsif rule == 'limit webhooks' && webhook_alert_due.call(request.ip)
    # Chaque refus est un webhook Spot-Hit perdu ; une alerte par adresse et par heure ménage le quota Rollbar.
    Rollbar.error('Rack::Attack limit webhooks', path: request.path, ip: request.ip)
  end
end
