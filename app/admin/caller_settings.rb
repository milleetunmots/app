ActiveAdmin.register_page 'Réglages de RDV' do
  menu false

  content do
    render partial: 'admin/admin_user_can_send_automatic_sms_parameters/modal'
    render partial: 'admin/admin_user_can_send_automatic_sms_parameters/settings_panel', locals: { access_to_settings: false }

    slots = AdminUser::ListCallSessionSlotsService.new(admin_user: current_admin_user).call.slots

    render partial: 'admin/admin_user_can_send_automatic_sms_parameters/call_session_date_overrides',
           locals: { slots: slots, selected_sections: call_session_slots_selected_sections(params) }
  end

  page_action :toggle_automatic_sms, method: :post do
    current_admin_user.update!(can_send_automatic_sms: !current_admin_user.can_send_automatic_sms)
    notice = current_admin_user.can_send_automatic_sms ? 'SMS de RDV activés' : 'SMS de RDV désactivés'
    redirect_to admin_reglages_de_rdv_path, notice: notice
  end

  page_action :upsert_call_session_date_override, method: :post do
    override = CallSessionDateOverride.find_or_initialize_by(
      admin_user: current_admin_user,
      group_id: params[:group_id],
      call_session: params[:call_session].to_i
    )
    authorize! :manage, override
    override.start_date = params[:start_date]
    override.end_date = params[:end_date]

    if override.locked?
      message = "Cette plage de RDV n'est plus modifiable : sa date limite est dépassée."
      render json: { ok: false, errors: [message] }, status: :unprocessable_entity
    elsif override.save
      render json: { ok: true, id: override.id }
    else
      render json: { ok: false, errors: override.errors.full_messages }, status: :unprocessable_entity
    end
  end

  page_action :reset_call_session_date_override, method: :delete do
    scope = CallSessionDateOverride.where(
      admin_user: current_admin_user,
      group_id: params[:group_id],
      call_session: params[:call_session].to_i
    )
    scope.each { |override| authorize! :manage, override }

    if scope.all?(&:resettable?)
      scope.destroy_all
      render json: { ok: true }
    else
      minimum = CallSessionDateOverride.minimum_start_date.strftime('%d/%m/%Y')
      message = "La plage de RDV ne peut plus être réinitialisée : la session d'appel commence avant le #{minimum}."
      render json: { ok: false, errors: [message] }, status: :unprocessable_entity
    end
  end
end
