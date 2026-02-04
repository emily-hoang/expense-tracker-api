class CsvImportJob < ApplicationJob
  queue_as :default
  
  def perform(user_id, file_path, options = {})
    user = User.find(user_id)
    
    result = Services::CsvImportService.new(user, file_path, options).call
    
    # Send notification to user
    if result.success
      ImportMailer.import_completed(user, result.import_record).deliver_later
    else
      ImportMailer.import_failed(user, result.import_record).deliver_later
    end
    
    # Clean up uploaded file
    File.delete(file_path) if File.exist?(file_path)
  rescue StandardError => e
    Rails.logger.error("CSV Import Job failed: #{e.message}")
    raise
  end
end
