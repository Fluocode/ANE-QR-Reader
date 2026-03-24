package com.fluocode.ane.barcodescanner;

import com.adobe.fre.FREContext;
import com.adobe.fre.FREExtension;

/**
 * ANE entry type declared in {@code extension.xml}. AIR instantiates this class and calls
 * {@link #createContext(String)} when ActionScript creates an {@code ExtensionContext}.
 * On Android the Adobe entry point is the {@link FREExtension} interface, implemented here.
 */
public class BarcodeScannerANE implements FREExtension {

    @Override
    public void initialize() {
    }

    @Override
    public FREContext createContext(String extId) {
        return new BarcodeScannerContext();
    }

    @Override
    public void dispose() {
    }
}
