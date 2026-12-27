# frozen_string_literal: true

# Email addresses, tokens, passwords, the setup secret, Google's OAuth code and state, and admin searches never
# appear in logs. Symbols match any key that contains them, so code, state and q match only themselves: the
# subscriber list's state filter stays readable.
Rails.application.config.filter_parameters += [:email, :token, :website, :passw, :secret,
                                               /\Acode\z/, /\Astate\z/, /\Aq\z/]
