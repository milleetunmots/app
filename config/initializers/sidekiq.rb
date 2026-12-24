# La file `low` reçoit les webhooks Spot Hit : plusieurs milliers de jobs en
# rafale à chaque campagne. Dans sa propre capsule, elle ne prend jamais les
# threads des jobs métier et sa charge sur la base reste plafonnée.
#
# Activée par SIDEKIQ_LOW_QUEUE_CONCURRENCY (nombre de threads dédiés). Chaque
# thread tient une connexion : le pool ActiveRecord de Sidekiq doit couvrir la
# concurrence par défaut plus celle-ci.
module SidekiqLowQueueCapsule
  QUEUE = 'low'.freeze

  def self.configure(config, concurrency)
    concurrency = concurrency.to_i
    return unless concurrency.positive?

    config.queues = config.queues - [QUEUE]
    config.capsule(QUEUE) do |capsule|
      capsule.concurrency = concurrency
      capsule.queues = [QUEUE]
    end
  end
end

if defined?(Sidekiq)
  sidekiq_config = { url: ENV['REDIS_URL'] }
  Sidekiq.default_job_options[:max_retries] = 5

  Sidekiq.configure_server do |config|
    config.redis = sidekiq_config
    # Les files de config/sidekiq.yml sont déjà chargées à ce stade du démarrage.
    SidekiqLowQueueCapsule.configure(config, ENV.fetch('SIDEKIQ_LOW_QUEUE_CONCURRENCY', nil))
  end

  Sidekiq.configure_client do |config|
    config.redis = sidekiq_config
  end
end
