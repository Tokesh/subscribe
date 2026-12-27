# frozen_string_literal: true

# Signs users in with a server-side Session, found from a signed cookie, so any session can be revoked.
# Sessions end after Session::IDLE_TIMEOUT without use.
module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**)
      skip_before_action(:require_authentication, **)
    end
  end

  private

  def authenticated?
    resume_session.present?
  end

  def require_authentication
    resume_session || request_authentication
  end

  def resume_session
    Current.session ||= find_session_by_cookie
  end

  # Using a session keeps it, and its cookie, alive for another Session::IDLE_TIMEOUT.
  def find_session_by_cookie
    id = cookies.signed[:session_id]
    session_record = Session.active.where(id: id).first if id
    keep_alive(session_record) if session_record && !session_record.seen_recently?
    session_record
  end

  def keep_alive(session_record)
    session_record.seen!
    remember_session(session_record)
  end

  def request_authentication
    session[:return_to_after_authenticating] = request.url if request.get?
    redirect_to User.setup_needed? ? new_admin_setup_path : new_admin_session_path
  end

  def after_authentication_url
    session.delete(:return_to_after_authenticating) || admin_root_url
  end

  def start_new_session_for(user)
    reset_session_keeping_return_to
    Current.session = user.sessions.create!(user_agent: request.user_agent.to_s.first(500),
                                            ip_address: request.remote_ip)
    remember_session(Current.session)
  end

  def remember_session(session_record)
    cookies.signed[:session_id] = { value: session_record.id.to_s, httponly: true, same_site: :lax,
                                    expires: Session::IDLE_TIMEOUT.from_now }
  end

  # A new Rails session, so nothing set before signing in carries over, except the page to return to.
  def reset_session_keeping_return_to
    return_to = session[:return_to_after_authenticating]
    reset_session
    session[:return_to_after_authenticating] = return_to if return_to
  end

  def terminate_session
    Current.session&.delete
    Current.session = nil
    cookies.delete(:session_id)
    reset_session
  end
end
