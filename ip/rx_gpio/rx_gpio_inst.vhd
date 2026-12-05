	component rx_gpio is
		port (
			ck     : in  std_logic                    := 'X';             -- export
			dout   : out std_logic_vector(9 downto 0);                    -- export
			pad_in : in  std_logic_vector(4 downto 0) := (others => 'X')  -- export
		);
	end component rx_gpio;

	u0 : component rx_gpio
		port map (
			ck     => CONNECTED_TO_ck,     --     ck.export
			dout   => CONNECTED_TO_dout,   --   dout.export
			pad_in => CONNECTED_TO_pad_in  -- pad_in.export
		);

