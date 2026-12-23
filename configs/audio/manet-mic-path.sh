#!/system/bin/sh
# The mics on this board are the WCD939x analog inputs (AMIC1/AMIC5). Every
# cdc_dmic*_pinctrl and SWR DMIC node is disabled in the DT, so the TX DMIC
# routes in the stock mixer_paths cannot power up. libaudioroute is a stub here
# (PAL never applies a path by itself), so an init service programs the capture
# kcontrols once at boot; DAPM then powers them up when a stream starts.
# Match the stock overlay gains: ADC1/ADC3 8, TX_DEC2 114, TX_DEC5 84.
T=/vendor/bin/tinymix
set_ctl() {
    _out=$($T -D 0 "$1" "$2" 2>&1); _rc=$?
    [ -n "$_out" ] || [ $_rc -ne 0 ] && log -t micpath "[rc=$_rc] $1 = $2 :: $_out"
    return $_rc
}
set_ctl "TX DEC2 MUX" SWR_MIC
set_ctl "IIR0 INP0 MUX" DEC2
set_ctl "TX SMIC MUX2" SWR_MIC4
set_ctl "TX_AIF1_CAP Mixer DEC2" 1
set_ctl "ADC1 ChMap" SWRM_TX2_CH1
set_ctl "ADC1 MUX" CH1_AMIC1
set_ctl "TX0 MODE" ADC_LP
set_ctl "ADC1_MIXER Switch" 1
set_ctl "AMIC1_MIXER Switch" 1
set_ctl "ADC1 Volume" 8
set_ctl "TX_DEC2 Volume" 114
set_ctl "TX DEC5 MUX" SWR_MIC
set_ctl "TX SMIC MUX5" SWR_MIC8
set_ctl "TX_AIF1_CAP Mixer DEC5" 1
set_ctl "ADC3 ChMap" SWRM_TX3_CH1
set_ctl "ADC3 MUX" CH3_AMIC5
set_ctl "TX2 MODE" ADC_LP
set_ctl "ADC3_MIXER Switch" 1
set_ctl "AMIC5_MIXER Switch" 1
set_ctl "ADC3 Volume" 8
set_ctl "TX_DEC5 Volume" 84
exit 0
