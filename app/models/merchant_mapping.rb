class MerchantMapping < ApplicationRecord
  belongs_to :user
  belongs_to :category
  
  validates :merchant_pattern, presence: true, uniqueness: { scope: :user_id }
  validates :merchant_name, presence: true
  
  scope :for_user, ->(user) { where(user: user) }
  scope :most_used, -> { order(usage_count: :desc) }
  
  def matches?(description)
    regex = Regexp.new(merchant_pattern, Regexp::IGNORECASE)
    description.match?(regex)
  end
  
  def increment_usage!
    increment!(:usage_count)
  end
end
