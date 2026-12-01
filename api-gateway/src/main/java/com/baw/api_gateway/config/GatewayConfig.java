package com.baw.api_gateway.config;

import org.springframework.cloud.gateway.filter.ratelimit.KeyResolver;
import org.springframework.cloud.gateway.support.ipresolver.XForwardedRemoteAddressResolver;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import reactor.core.publisher.Mono;

import java.net.InetSocketAddress;

@Configuration
public class GatewayConfig {

    //client ip from X-Forwarded-For set by ingress, safe only behind NetworkPolicy
    private final XForwardedRemoteAddressResolver clientIpResolver =
            XForwardedRemoteAddressResolver.maxTrustedIndex(1);

    @Bean
    public KeyResolver ipKeyResolver() {
        return exchange -> {
            InetSocketAddress address = clientIpResolver.resolve(exchange);
            if (address == null || address.getAddress() == null) {
                return Mono.just("unknown");
            }
            return Mono.just(address.getAddress().getHostAddress()); //client ip becomes the Redis key
        };
    }
}
