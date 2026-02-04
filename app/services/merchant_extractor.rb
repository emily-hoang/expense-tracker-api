module Services
  class MerchantExtractor
    # Common patterns in transaction descriptions
    PATTERNS = {
      visa: /VISA-(.+?)\s{2,}/, # Match VISA- followed by merchant, then multiple spaces
      sq: /SQ \*(.+?)\s{2,}/,   # Square payments
      pos: /POS #\d+-(.+?)\\/,   # POS transactions
      default: /^(.+?)\s{2,}/    # Fallback: first part before multiple spaces
    }.freeze
    
    def initialize(description)
      @description = description.to_s.strip
    end
    
    def extract
      return nil if @description.empty?
      
      # Try each pattern
      PATTERNS.each do |_type, pattern|
        match = @description.match(pattern)
        return clean_merchant_name(match[1]) if match
      end
      
      # If no pattern matches, use first word/phrase
      first_part = @description.split(/\s{2,}/).first
      clean_merchant_name(first_part)
    end
    
    private
    
    def clean_merchant_name(name)
      return nil unless name
      
      # Remove trailing location info, card numbers, etc.
      cleaned = name.gsub(/AU#\d+.*/, '')
                    .gsub(/\(Ref\.\d+\)/, '')
                    .gsub(/Android Pay/, '')
                    .strip
      
      # Capitalize properly
      cleaned.split(' ').map(&:capitalize).join(' ')
    end
  end
end
