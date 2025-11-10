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
    response_body = openai_api_call(@message.prompt)
    @message.response = response_body['choices'][0]['message']['content']
    @message.save

    render json: {
      prompt: @message.prompt,
      response: @message.response
    }
  end

  private

  def message_params
    params.require(:message).permit(:prompt)
  end

  def openai_api_call(prompt)
    uri = URI('https://api.openai.com/v1/chat/completions')
    
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    
    # 開発環境でのみSSL検証を調整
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
    
    response = http.request(request)
    JSON.parse(response.body)
  end
end