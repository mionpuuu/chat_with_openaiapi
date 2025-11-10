require 'net/http'
require 'uri'
require 'json'

class MessagesController < ApplicationController
  def index
    @messages = Message.all
    @message = Message.new
  end

  def create
    @message = Message.new(message_params)
    
    begin
      response = openai_api_call(@message.prompt)
      
      # HTTPステータスコードが200番台（成功）かチェック
      if response.is_a?(Net::HTTPSuccess)
        response_body = JSON.parse(response.body)
        @message.response = response_body['choices'][0]['message']['content']
        
        if @message.save
          render json: { 
            prompt: @message.prompt,
            response: @message.response 
          }
        else
          render json: { error: @message.errors.full_messages.join(', ') }, status: :unprocessable_entity
        end
      else
        render json: { error: "APIリクエストが失敗しました (ステータス: #{response.code})" }, status: :unprocessable_entity
      end
    rescue JSON::ParserError => e
      render json: { error: 'レスポンスの解析に失敗しました' }, status: :unprocessable_entity
    rescue StandardError => e
      Rails.logger.error("OpenAI API Error: #{e.message}")
      render json: { error: 'APIリクエスト中にエラーが発生しました' }, status: :internal_server_error
    end
  end

  private

  def message_params
    params.require(:message).permit(:prompt)
  end

  def openai_api_call(prompt)
    uri = URI('https://api.openai.com/v1/chat/completions')
    
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    
    if Rails.env.development?
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE
    end
    
    request = Net::HTTP::Post.new(uri.path)
    request['Content-Type'] = 'application/json'
    request['Authorization'] = "Bearer #{ENV['OPENAI_API_KEY']}"
    
    request.body = {
      model: "gpt-4o",
      messages: [{ role: "user", content: prompt }]
    }.to_json
    
    http.request(request)  # Net::HTTPResponseオブジェクトを返す
  end
end