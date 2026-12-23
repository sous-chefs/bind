# frozen_string_literal: true

require 'spec_helper'

describe 'BIND configuration controls' do
  platform 'centos', '8'
  step_into :bind_config, :bind_service
  include_context 'version_stub'

  context 'when changing an alternate instance' do
    recipe do
      bind_service 'office' do
        service_name 'named-office'
        config_change_action :reload
        action :reload
      end
      bind_config 'default' do
        bind_service 'office'
        options_file '/etc/other.options'
        additional_config_files ['/etc/site.conf', 'site.conf', '/etc/named/site.conf']
        per_view_additional_config_files ['/etc/view.conf']
        statistics_channel 'address' => '127.0.0.1', 'port' => 8080, 'allow' => %w(localhost localnets)
      end
    end

    it { is_expected.to reload_service('named-office') }
    it { expect(chef_run.template('/etc/other.options')).to notify('bind_service[office]').to(:reload) }
    it { expect(chef_run.template('/etc/named.conf')).to notify('bind_service[office]').to(:reload) }

    it 'resolves absolute, relative and custom option paths once' do
      expect(chef_run).to render_file('/etc/named.conf').with_content { |text|
        %w(/etc/other.options /etc/site.conf /etc/named/site.conf /etc/view.conf).each do |file|
          expect(text.scan(%(include "#{file}";)).size).to eq(1)
        end
      }
    end

    it { is_expected.to render_file('/etc/other.options').with_content('inet 127.0.0.1 port 8080 allow { localhost; localnets; };') }
  end

  context 'with typed options' do
    recipe do
      bind_service 'default' do
        action :nothing
      end
      bind_config 'default' do
        options ['recursion yes;', 'notify no;']
        recursion false
        minimal_responses true
        empty_zones_enable false
        max_cache_ttl 600
        max_ncache_ttl 0
        recursive_clients 500
        tcp_clients 150
        statistics_channel []
      end
    end

    it 'retains explicit zero and false without duplicate directives' do
      expect(chef_run).to render_file('/etc/named/named.options').with_content { |text|
        ['recursion no', 'minimal-responses yes', 'empty-zones-enable no', 'max-cache-ttl 600',
         'max-ncache-ttl 0', 'recursive-clients 500', 'tcp-clients 150', 'notify no'].each do |option|
          expect(text).to include("#{option};")
        end
        expect(text).not_to match(/;;|recursion yes|statistics-channels/)
      }
    end

    it 'rejects invalid limits' do
      config = chef_run.find_resource(:bind_config, 'default')
      { max_cache_ttl: -1, max_ncache_ttl: -1, recursive_clients: 0, tcp_clients: 0 }.each do |key, value|
        expect { config.public_send(key, value) }.to raise_error(Chef::Exceptions::ValidationFailed)
      end
    end
  end
end
