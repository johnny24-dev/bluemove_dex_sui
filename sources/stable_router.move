module bluemove_dex::stable_router {
    use sui::coin::Coin;
    use bluemove_dex::stable_swap::{LSP, Dex_Stable_Info, get_stable_pool, check_stable_pool_exist, add_stable_swap_event_internal};
    use bluemove_dex::stable_swap;
    use sui::tx_context::TxContext;
    use bluemove_dex::utils::{sort_token_type, destroy_zero_coin};
    use sui::tx_context;
    use sui::transfer;
    use sui::coin;
    use sui::pay;
    use sui::clock::Clock;

    const FEE_TO:address = @0x85bf745a737a34bf73f360c22d5c8aea1f1767f3c458f5269a7c2f821b9d3781;
    const DEV:address = @0x049cc391ab4d3503e03dbb24c4f9e28f3cdd2ddf8a459e0d43012c3868ffefa1;

    const ERROR_NOT_ALLOWED:u64 = 1;


    public entry fun create_stable_pool<X,Y>(
        // coins_x:vector<Coin<X>>,
        coins_x:Coin<X>,
        _coin_x_value:u64,
        // coins_y:vector<Coin<Y>>,
        coins_y:Coin<Y>,
        _coin_y_value:u64,
        x_decimal:u8,
        y_decimal:u8,
        fee:u64,
        dao_fee:u64,
        dex_info:&mut Dex_Stable_Info,
        clock:&Clock,
        ctx:&mut TxContext
    ){
        let sender_address = tx_context::sender(ctx);
        assert!(sender_address == DEV, ERROR_NOT_ALLOWED);
        // let coin_x = split_and_keep_coin(coin_x_value,coins_x,ctx);
        // let coin_y = split_and_keep_coin(coin_y_value,coins_y,ctx);
        if(!(check_stable_pool_exist<X,Y>(dex_info) || check_stable_pool_exist<Y,X>(dex_info))){
            stable_swap::create_pool<X,Y>(x_decimal,y_decimal,fee,dao_fee,dex_info,clock,ctx);
        };
        if(sort_token_type<X,Y>()){
            let pool = get_stable_pool<X,Y>(dex_info);
            let (coin_x_remainder, coin_y_remainder, lp_coins) = stable_swap::add_liquidity(pool,clock,coins_x,0,coins_y,0,ctx);
            destroy_zero_coin(coin_x_remainder,sender_address);
            destroy_zero_coin(coin_y_remainder,sender_address);
            transfer::public_transfer(lp_coins,sender_address);
        }else{
            let pool = get_stable_pool<Y,X>(dex_info);
            let (coin_x_remainder, coin_y_remainder, lp_coins) = stable_swap::add_liquidity(pool,clock,coins_y,0,coins_x,0,ctx);
            destroy_zero_coin(coin_x_remainder,sender_address);
            destroy_zero_coin(coin_y_remainder,sender_address);
            transfer::public_transfer(lp_coins,sender_address);
        }
    }


    /// Add new liquidity into pool `X`/`Y` and get liquidity coin `LP`.
    /// * `coin_x_val` - amount of coin `X` to add as liquidity.
    /// * `coin_x_val_min` - minimum amount of coin `X` to add as liquidity (slippage).
    /// * `coin_y_val` - minimum amount of coin `Y` to add as liquidity.
    /// * `coin_y_val_min` - minimum amount of coin `Y` to add as liquidity (slippage).
    ///
    /// Note: X, Y generic coin parameters must be sorted.
    public entry fun add_stable_liquidity<X, Y>(
        // coins_x:vector<Coin<X>>,
        coins_x:Coin<X>,
        coin_x_val: u64,
        coin_x_val_min: u64,
        // coins_y:vector<Coin<Y>>,
        coins_y:Coin<Y>,
        coin_y_val: u64,
        coin_y_val_min: u64,
        dex_info:&mut Dex_Stable_Info,
        clock:&Clock,
        ctx:&mut TxContext
    ) {
        let sender_address = tx_context::sender(ctx);
        let coin_x = coin::split(&mut coins_x, coin_x_val, ctx);
        pay::keep(coins_x,ctx);
        let coin_y = coin::split(&mut coins_y, coin_y_val, ctx);
        pay::keep(coins_y,ctx);
        // let coin_x = split_and_keep_coin(coin_x_val,coins_x,ctx);
        // let coin_y = split_and_keep_coin(coin_y_val,coins_y,ctx);
        if(sort_token_type<X,Y>()){
            let pool = get_stable_pool<X,Y>(dex_info);
            let (coin_x_remainder, coin_y_remainder, lp_coins) =
                stable_swap::add_liquidity<X, Y>(
                    pool,
                    clock,
                    coin_x,
                    coin_x_val_min,
                    coin_y,
                    coin_y_val_min,
                    ctx
                );
            destroy_zero_coin(coin_x_remainder,sender_address);
            destroy_zero_coin(coin_y_remainder,sender_address);
            transfer::public_transfer(lp_coins,sender_address);
        }else{
            let pool = get_stable_pool<Y,X>(dex_info);
            let (coin_x_remainder, coin_y_remainder, lp_coins) =
                stable_swap::add_liquidity<Y, X>(
                    pool,
                    clock,
                    coin_y,
                    coin_y_val_min,
                    coin_x,
                    coin_x_val_min,
                    ctx
                );
            destroy_zero_coin(coin_x_remainder,sender_address);
            destroy_zero_coin(coin_y_remainder,sender_address);
            transfer::public_transfer(lp_coins,sender_address);
        };
    }

    /// Remove (burn) liquidity coins `LP` from account, get `X` and`Y` coins back.
    /// * `lp_val` - amount of `LP` coins to burn.
    /// * `min_x_out_val` - minimum amount of X coins to get.
    /// * `min_y_out_val` - minimum amount of Y coins to get.
    ///
    /// Note: X, Y generic coin parameters must be sorted.
    public entry fun remove_liquidity<X, Y>(
        // lp_coins:vector<Coin<LSP<X,Y>>>,
        lp_coins:Coin<LSP<X,Y>>,
        lp_val: u64,
        min_x_out_val: u64,
        min_y_out_val: u64,
        dex_info:&mut Dex_Stable_Info,
        clock:&Clock,
        ctx:&mut TxContext
    ) {
        let sender_address = tx_context::sender(ctx);
        // let lp_coin = split_and_keep_coin(lp_val,lp_coins,ctx);
        let lp = coin::split(&mut lp_coins, lp_val, ctx);
        pay::keep(lp_coins,ctx);
        let pool = get_stable_pool<X,Y>(dex_info);
        let (coin_x, coin_y) = stable_swap::remove_liquidity<X, Y>(
            pool,
            clock,
            lp,
            min_x_out_val,
            min_y_out_val,
            ctx
        );
        transfer::public_transfer(coin_x,sender_address);
        transfer::public_transfer(coin_y,sender_address);
    }

    /// Swap exact coin `X` for at least minimum coin `Y`.
    /// * `coin_val` - amount of coins `X` to swap.
    /// * `coin_out_min_val` - minimum expected amount of coins `Y` to get.
    public entry fun swap_exact_input<X, Y>(
        // coins_in:vector<Coin<X>>,
        coins_in:Coin<X>,
        coin_in_val: u64,
        coin_out_min_val: u64,
        dex_info:&mut Dex_Stable_Info,
        clock:&Clock,
        ctx:&mut TxContext
    ) {
        // let coin_x = split_and_keep_coin(coin_in_val,coins_in,ctx);
        let coin_x = coin::split(&mut coins_in, coin_in_val,ctx);
        pay::keep(coins_in,ctx);

        let sender_address = tx_context::sender(ctx);
        let coin_out_val = if(sort_token_type<X,Y>()){
            let pool = get_stable_pool<X,Y>(dex_info);
            let coin_y = stable_swap::swap_exact_x_to_y<X, Y>(
                pool,
                clock,
                coin_x,
                coin_out_min_val,
                ctx
            );
            let amount = coin::value(&coin_y);
            transfer::public_transfer(coin_y,sender_address);
            amount
        }else{
            let pool = get_stable_pool<Y,X>(dex_info);
            let coin_y = stable_swap::swap_exact_y_to_x<Y, X>(
                pool,
                clock,
                coin_x,
                coin_out_min_val,
                ctx
            );
            let amount = coin::value(&coin_y);
            transfer::public_transfer(coin_y,sender_address);
            amount
        };
        add_stable_swap_event_internal<X,Y>(coin_in_val,0,0,coin_out_val,dex_info,ctx);
    }

    /// Swap exact coin `X` for at least minimum coin `Y`.
    /// * `coin_val` - amount of coins `X` to swap.
    /// * `coin_out_min_val` - minimum expected amount of coins `Y` to get.
    public fun swap_exact_input_<X, Y>(
        // coins_in:vector<Coin<X>>,
        coins_in:Coin<X>,
        coin_in_val: u64,
        coin_out_min_val: u64,
        dex_info:&mut Dex_Stable_Info,
        clock:&Clock,
        ctx:&mut TxContext
    ): Coin<Y> {
        // let coin_x = split_and_keep_coin(coin_in_val,coins_in,ctx);
        let coin_x = coin::split(&mut coins_in, coin_in_val,ctx);
        pay::keep(coins_in,ctx);
        // let sender_address = tx_context::sender(ctx);
        let (coin_out_val, coin_out) = if(sort_token_type<X,Y>()){
            let pool = get_stable_pool<X,Y>(dex_info);
            let coin_y = stable_swap::swap_exact_x_to_y<X, Y>(
                pool,
                clock,
                coin_x,
                coin_out_min_val,
                ctx
            );
            let amount = coin::value(&coin_y);
            // transfer::public_transfer(coin_y,sender_address);
            (amount, coin_y)
        }else{
            let pool = get_stable_pool<Y,X>(dex_info);
            let coin_y = stable_swap::swap_exact_y_to_x<Y, X>(
                pool,
                clock,
                coin_x,
                coin_out_min_val,
                ctx
            );
            let amount = coin::value(&coin_y);
            // transfer::public_transfer(coin_y,sender_address);
            (amount, coin_y)
        };
        add_stable_swap_event_internal<X,Y>(coin_in_val,0,0,coin_out_val,dex_info,ctx);
        coin_out
    }

    /// Swap maximum coin `X` for exact coin `Y`.
    /// * `coin_val_max` - how much of coins `X` can be used to get `Y` coin.
    /// * `coin_out` - how much of coins `Y` should be returned.
    public entry fun swap_exact_output<X, Y>(
        // coins_in:vector<Coin<X>>,
        coins_in:Coin<X>,
        coin_in_val_max: u64,
        coin_out: u64,
        dex_info:&mut Dex_Stable_Info,
        clock:&Clock,
        ctx:&mut TxContext
    ) {
        // let coin_x = split_and_keep_coin(coin_in_val_max,coins_in,ctx);

        let coin_x = coin::split(&mut coins_in, coin_in_val_max,ctx);
        pay::keep(coins_in,ctx);

        let sender_address = tx_context::sender(ctx);
        let coin_in_val = if(sort_token_type<X,Y>()){
            let pool = get_stable_pool<X,Y>(dex_info);
            let (coin_y,coin_in_val) = stable_swap::swap_x_to_exact_y<X, Y>(
                pool,
                clock,
                coin_x,
                coin_out,
                ctx
            );
            destroy_zero_coin(coin_y,sender_address);
            coin_in_val
        }else{
            let pool = get_stable_pool<Y,X>(dex_info);
            let (coin_y,coin_in_val) = stable_swap::swap_y_to_exact_x<Y, X>(
                pool,
                clock,
                coin_x,
                coin_out,
                ctx
            );
            destroy_zero_coin(coin_y,sender_address);
            coin_in_val
        };
        add_stable_swap_event_internal<X,Y>(coin_in_val,0,0,coin_out,dex_info,ctx);
    }

    /// Swap maximum coin `X` for exact coin `Y`.
    /// * `coin_val_max` - how much of coins `X` can be used to get `Y` coin.
    /// * `coin_out` - how much of coins `Y` should be returned.
    public fun swap_exact_output_<X, Y>(
        // coins_in:vector<Coin<X>>,
        coins_in:Coin<X>,
        coin_in_val_max: u64,
        coin_out: u64,
        dex_info:&mut Dex_Stable_Info,
        clock:&Clock,
        ctx:&mut TxContext
    ): Coin<Y> {
        // let coin_x = split_and_keep_coin(coin_in_val_max,coins_in,ctx);
        // let sender_address = tx_context::sender(ctx);

        let coin_x = coin::split(&mut coins_in, coin_in_val_max,ctx);
        pay::keep(coins_in,ctx);

        let (coin_in_val, coin_y) = if(sort_token_type<X,Y>()){
            let pool = get_stable_pool<X,Y>(dex_info);
            let (coin_y,coin_in_val) = stable_swap::swap_x_to_exact_y<X, Y>(
                pool,
                clock,
                coin_x,
                coin_out,
                ctx
            );
            // destroy_zero_coin(coin_y,sender_address);
            (coin_in_val, coin_y)
        }else{
            let pool = get_stable_pool<Y,X>(dex_info);
            let (coin_y,coin_in_val) = stable_swap::swap_y_to_exact_x<Y, X>(
                pool,
                clock,
                coin_x,
                coin_out,
                ctx
            );
            // destroy_zero_coin(coin_x,sender_address);
            // destroy_zero_coin(coin_y,sender_address);
            (coin_in_val, coin_y)
        };
        add_stable_swap_event_internal<X,Y>(coin_in_val,0,0,coin_out,dex_info,ctx);
        coin_y
    }

}
