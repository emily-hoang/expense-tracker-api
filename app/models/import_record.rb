class ImportRecord < ApplicationRecord
  belongs_to :user
  has_many :expenses, dependent: :nullify
  
  validates :filename, presence: true
  validates :status, inclusion: { 
    in: %w[pending processing completed failed partial] 
  }
  
  scope :recent, -> { order(created_at: :desc) }
  scope :completed, -> { where(status: 'completed') }
  scope :failed, -> { where(status: 'failed') }
  
  def success_rate
    return 0 if total_rows.zero?
    (imported_count.to_f / total_rows * 100).round(2)
  end
  
  def in_progress?
    status == 'processing'
  end
  
  def add_error(message)
    self.error_messages ||= []
    self.error_messages << message
  end
end
