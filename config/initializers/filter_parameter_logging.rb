# frozen_string_literal: true

# Email addresses and tokens never appear in logs.
Rails.application.config.filter_parameters += %i[email token website]
