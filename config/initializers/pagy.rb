# frozen_string_literal: true

# Pagy initializer for API pagination
# See https://ddnexus.github.io/pagy/docs/api/pagy

require 'pagy/extras/overflow'
require 'pagy/extras/metadata'

# Default configuration
Pagy::DEFAULT[:page]   = 1       # default page to display
Pagy::DEFAULT[:items]  = 20      # default items per page
Pagy::DEFAULT[:outset] = 0       # extra items for next page
Pagy::DEFAULT[:size]   = [1,4,4,1] # nav bar size

# Overflow handling: what to do when page is out of range
# :empty_page - return empty page
# :last_page - redirect to last page
# :exception - raise Pagy::OverflowError
Pagy::DEFAULT[:overflow] = :empty_page

# Maximum items per page (enforced limit)
Pagy::DEFAULT[:max_items] = 100

# Enable metadata for API responses
Pagy::DEFAULT[:metadata] = [
  :page,
  :items,
  :count,
  :pages,
  :last,
  :next,
  :prev,
  :from,
  :to
]
