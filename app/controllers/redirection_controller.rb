class RedirectionController < ApplicationController
  skip_before_action :authenticate_admin_user!

  def visit
    @redirection_url = RedirectionUrl.where(
      id: params[:id],
      security_code: params[:security_code]
    ).first

    not_found and return if @redirection_url.nil?

    if admin_user_signed_in?
      puts "Not tracking visit since an admin is connected"
    else
      @redirection_url.redirection_url_visits.create!(occurred_at: Time.zone.now)
    end

    redirect_to @redirection_url.destination_url
  end
end
