module ActiveAdmin
  module CallSessionSlotsHelper
    CALL_SESSION_SLOTS_DEFAULT_SECTIONS = %i[in_progress upcoming].freeze
    CALL_SESSION_SLOTS_FILTER_LABELS = { in_progress: 'En cours', upcoming: 'À venir', past: 'Passées' }.freeze
    CALL_SESSION_SLOTS_TITLES = { in_progress: 'Sessions en cours', upcoming: 'Sessions à venir', past: 'Sessions passées' }.freeze
    CALL_SESSION_SLOTS_HINTS = {
      in_progress: "Déjà démarrées. La plage reste modifiable tant que le SMS n'est pas parti.",
      upcoming: "Plages modifiables jusqu'à la veille de l'envoi du SMS."
    }.freeze
    CALL_SESSION_SLOTS_TAGS = { in_progress: ['En cours', 'yellow'], upcoming: ['À venir', 'blue'], past: ['Passée', nil] }.freeze

    # Sans paramètre, la page s'ouvre sur les filtres par défaut ; un paramètre vide les décoche tous.
    def call_session_slots_selected_sections(params)
      return CALL_SESSION_SLOTS_DEFAULT_SECTIONS unless params.key?(:sections)

      AdminUser::ListCallSessionSlotsService::SECTIONS & params[:sections].to_s.split(',').map(&:to_sym)
    end

    def call_session_slots_displayed_sections(selected_sections)
      selected_sections.presence || AdminUser::ListCallSessionSlotsService::SECTIONS
    end

    def call_session_slots_for(section, slots)
      slots.select { |slot| slot[:section] == section }
    end

    def call_session_slots_nothing_displayed?(selected_sections, slots)
      call_session_slots_displayed_sections(selected_sections).none? { |section| call_session_slots_for(section, slots).any? }
    end

    def call_session_slots_filter_link(section, selected_sections, slots)
      pressed = selected_sections.include?(section)
      toggled = pressed ? selected_sections - [section] : selected_sections + [section]
      count = call_session_slots_for(section, slots).size
      path = admin_reglages_de_rdv_path(sections: (AdminUser::ListCallSessionSlotsService::SECTIONS & toggled).join(','))

      label = content_tag(:span, CALL_SESSION_SLOTS_FILTER_LABELS[section], class: 'call-session-slots-filter__label')
      counter = content_tag(:span, "(#{count})", class: 'call-session-slots-filter__count')
      link_to safe_join([label, counter], ' '), path, class: 'call-session-slots-filter', 'aria-pressed': pressed
    end

    def call_session_slots_section_title(section)
      CALL_SESSION_SLOTS_TITLES[section]
    end

    def call_session_slots_section_hint(section)
      CALL_SESSION_SLOTS_HINTS[section]
    end

    def call_session_slots_section_tag(section)
      label, color = CALL_SESSION_SLOTS_TAGS[section]
      content_tag(:span, label, class: ['status_tag', color].compact.join(' '))
    end

    # Affiché d'après la date d'envoi prévue, pas d'après l'envoi effectif.
    def call_session_slots_sms_label(slot)
      slot[:locked] ? 'Envoyé le' : 'Prévu le'
    end

    def call_session_slots_alert_label(slot)
      days = slot[:alert_days]
      return if days.nil?

      days.zero? ? "Aujourd'hui" : "J-#{days}"
    end
  end
end
