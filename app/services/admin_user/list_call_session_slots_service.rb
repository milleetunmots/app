class AdminUser

  class ListCallSessionSlotsService

    SECTIONS = %i[in_progress upcoming past].freeze
    SMS_OFFSET_DAYS = Parent::SendBeforeCallsMessageDailyService::SMS_OFFSET_DAYS
    ALERT_DAYS = 8

    attr_reader :slots, :errors

    def initialize(admin_user:)
      @admin_user = admin_user
      @date = Time.zone.today
      @slots = []
      @errors = []
    end

    def call
      @slots = Group.where(id: group_ids).flat_map { |group| group_slots(group) }
                    .sort_by { |slot| [slot[:session_start_date], slot[:group].id, slot[:call_session]] }
      self
    end

    private

    def group_ids
      @group_ids ||= assigned_group_ids | positioned_group_ids
    end

    def assigned_group_ids
      ChildSupport.all_supported_by(@admin_user.id).joins(:children).distinct.pluck('children.group_id').compact
    end

    def positioned_group_ids
      Group.kept.where(id: @admin_user.group_subscriptions.keys, is_programmed: false).ids
    end

    def group_slots(group)
      CallSessionDateOverride::CALL_SESSIONS.filter_map do |call_session|
        start_date = group[:"call#{call_session}_start_date"]
        next if start_date.blank?

        build_slot(group, call_session, start_date, group[:"call#{call_session}_end_date"])
      end
    end

    def build_slot(group, call_session, start_date, end_date)
      override = override_for(group, call_session, start_date, end_date)
      sms_date = override.start_date - SMS_OFFSET_DAYS.days
      {
        group: group, call_session: call_session, session_start_date: start_date, session_end_date: end_date,
        override: override, section: section_for(start_date, end_date),
        minimum_start_date: [start_date, CallSessionDateOverride.minimum_start_date].max,
        deadline: sms_date - 1.day, sms_date: sms_date, locked: @date >= sms_date,
        alert_days: (session_alert_days(start_date) if @date < sms_date),
        families_count: families_counts.fetch(group.id, 0),
        estimated_families_count: @admin_user.group_subscriptions[group.id.to_s] || 0
      }
    end

    def override_for(group, call_session, start_date, end_date)
      saved_overrides[[group.id, call_session]] || CallSessionDateOverride.new(
        admin_user: @admin_user, group: group, call_session: call_session, start_date: start_date, end_date: end_date
      )
    end

    # La réinitialisation sans rechargement ramène la plage à la session : l'alerte suit sa date limite.
    def session_alert_days(session_start_date)
      days = (session_start_date - SMS_OFFSET_DAYS.days - 1.day - @date).to_i
      days if days.between?(0, ALERT_DAYS)
    end

    def section_for(start_date, end_date)
      return :upcoming if @date < start_date
      return :past if end_date.present? && end_date < @date

      :in_progress
    end

    def saved_overrides
      @saved_overrides ||= CallSessionDateOverride.includes(:group).where(admin_user: @admin_user, group_id: group_ids)
                                                  .index_by { |override| [override.group_id, override.call_session] }
    end

    def families_counts
      @families_counts ||= ChildSupport.all_supported_by(@admin_user.id).joins(:children)
                                       .where(children: { group_id: group_ids })
                                       .group('children.group_id').distinct.count(:id)
    end
  end
end
